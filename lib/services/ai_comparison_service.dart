import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/image_comparison.dart';
import '../models/registro_obra.dart';
import 'registro_obra_service.dart';
import 'cloud_functions_service.dart';
import 'ponto_obra_service.dart';

class AIComparisonService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static const String _collectionName = 'image_comparisons';

  static Future<String> compareImages({
    required String baseRegistroId,
    required String comparedRegistroId,
  }) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw Exception('Usuário não autenticado');
      }

      final baseRegistro = await RegistroObraService.getRegistro(baseRegistroId);
      final comparedRegistro = await RegistroObraService.getRegistro(comparedRegistroId);

      if (baseRegistro == null || comparedRegistro == null) {
        throw Exception('Registros não encontrados');
      }

      if (baseRegistro.pontoObra != comparedRegistro.pontoObra) {
        throw Exception('As imagens devem ser do mesmo ponto da obra');
      }

      final comparisonId = _firestore.collection(_collectionName).doc().id;
      final now = DateTime.now();

      final comparison = ImageComparison(
        id: comparisonId,
        userId: user.uid,
        projectId: baseRegistro.projectId,
        pontoObra: baseRegistro.pontoObra,
        etapaObra: baseRegistro.etapaObra,
        baseImageUrl: baseRegistro.imageUrl,
        comparedImageUrl: comparedRegistro.imageUrl,
        baseRegistroId: baseRegistroId,
        comparedRegistroId: comparedRegistroId,
        status: ComparisonStatus.pending,
        timestamp: now,
        createdAt: now,
        updatedAt: now,
      );

      await _firestore
          .collection(_collectionName)
          .doc(comparisonId)
          .set(comparison.toFirestore());

      _processComparison(comparisonId, comparison);

      return comparisonId;
    } catch (e) {
      print('Erro ao comparar imagens: $e');
      rethrow;
    }
  }

  static Future<String> compareWithIdeal({
    required String projectId,
    required String pontoId,
    required String registroId,
  }) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw Exception('Usuário não autenticado');
      }

      final registro = await RegistroObraService.getRegistro(registroId);
      if (registro == null) {
        throw Exception('Registro não encontrado');
      }

      final ponto = await PontoObraService.getPonto(projectId: projectId, pontoId: pontoId);
      if (ponto == null || ponto.idealImageUrl == null) {
        throw Exception('Ponto não encontrado ou sem captura do modelo BIM');
      }

      final comparisonId = _firestore.collection(_collectionName).doc().id;
      final now = DateTime.now();

      final comparison = ImageComparison(
        id: comparisonId,
        userId: user.uid,
        projectId: projectId,
        pontoId: pontoId,
        pontoObra: registro.pontoObra,
        etapaObra: registro.etapaObra,
        baseImageUrl: ponto.idealImageUrl!,
        comparedImageUrl: registro.imageUrl,
        baseRegistroId: 'ponto:$pontoId:ideal',
        comparedRegistroId: registroId,
        status: ComparisonStatus.pending,
        timestamp: now,
        createdAt: now,
        updatedAt: now,
      );

      await _firestore.collection(_collectionName).doc(comparisonId).set(comparison.toFirestore());

      _processComparison(comparisonId, comparison, projectId: projectId, pontoId: pontoId);

      return comparisonId;
    } catch (e) {
      print('Erro ao comparar com modelo BIM: $e');
      rethrow;
    }
  }

  static Future<void> _processComparison(
    String comparisonId,
    ImageComparison comparison,
    {String? projectId, String? pontoId}
  ) async {
    try {
      await _firestore.collection(_collectionName).doc(comparisonId).update({
        'status': ComparisonStatus.processing.key,
        'updatedAt': DateTime.now(),
      });

      final result = await CloudFunctionsService.compareImages(
        baseImageUrl: comparison.baseImageUrl,
        comparedImageUrl: comparison.comparedImageUrl,
        pontoObra: comparison.pontoObra,
        etapaObra: comparison.etapaObra,
        projectId: projectId,
        pontoId: pontoId,
      );

      final evolutionPercentage = (result['evolutionPercentage'] as num?)?.toDouble();
      final similarityScore = (result['similarityScore'] as num?)?.toDouble();
      final detectedChanges = (result['detectedChanges'] as List<dynamic>?)
              ?.map((e) => DetectedChange.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [];
      final Map<String, dynamic>? metadata =
          result['metadata'] != null ? Map<String, dynamic>.from(result['metadata'] as Map) : null;

      await _firestore.collection(_collectionName).doc(comparisonId).update({
        'evolutionPercentage': evolutionPercentage,
        'similarityScore': similarityScore,
        'detectedChanges': detectedChanges.map((e) => e.toJson()).toList(),
        if (metadata != null) 'metadata': metadata,
        'status': ComparisonStatus.completed.key,
        'updatedAt': DateTime.now(),
      });
    } catch (e) {
      print('Erro ao processar comparação: $e');
      await _firestore.collection(_collectionName).doc(comparisonId).update({
        'status': ComparisonStatus.error.key,
        'errorMessage': e.toString(),
        'updatedAt': DateTime.now(),
      });
    }
  }

  static Future<ImageComparison?> getComparison(String id) async {
    try {
      final doc = await _firestore.collection(_collectionName).doc(id).get();
      if (doc.exists) {
        return ImageComparison.fromFirestore(doc.data()!, doc.id);
      }
      return null;
    } catch (e) {
      print('Erro ao buscar comparação: $e');
      return null;
    }
  }

  static Stream<List<ImageComparison>> getComparisonsStream(String userId) {
    return _firestore
        .collection(_collectionName)
        .where('userId', isEqualTo: userId)
        .snapshots()
        .map((snapshot) {
      final comparisons = snapshot.docs
          .map((doc) => ImageComparison.fromFirestore(doc.data(), doc.id))
          .toList();
      comparisons.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      
      return comparisons;
    });
  }

  static Future<List<ImageComparison>> getComparisonsByPonto(
    String userId,
    String pontoObra,
  ) async {
    try {
      final snapshot = await _firestore
          .collection(_collectionName)
          .where('userId', isEqualTo: userId)
          .get();

      final comparisons = snapshot.docs
          .map((doc) => ImageComparison.fromFirestore(doc.data(), doc.id))
          .where((comparison) => comparison.pontoObra == pontoObra)
          .toList();
      comparisons.sort((a, b) => b.timestamp.compareTo(a.timestamp));

      return comparisons;
    } catch (e) {
      print('Erro ao buscar comparações por ponto: $e');
      return [];
    }
  }

  static Future<List<ImageComparison>> getComparisonsByProject(
    String userId,
    String projectId,
  ) async {
    try {
      final snapshot = await _firestore
          .collection(_collectionName)
          .where('userId', isEqualTo: userId)
          .get();

      final comparisons = snapshot.docs
          .map((doc) => ImageComparison.fromFirestore(doc.data(), doc.id))
          .where((comparison) => comparison.projectId == projectId)
          .toList();
      comparisons.sort((a, b) => b.timestamp.compareTo(a.timestamp));

      return comparisons;
    } catch (e) {
      print('Erro ao buscar comparações por projeto: $e');
      return [];
    }
  }

  static Stream<List<ImageComparison>> getComparisonsByProjectAndPontoStream({
    required String userId,
    required String projectId,
    required String pontoId,
  }) {
    return _firestore
        .collection(_collectionName)
        .where('userId', isEqualTo: userId)
        .snapshots()
        .map((snapshot) {
      final comparisons = snapshot.docs
          .map((doc) => ImageComparison.fromFirestore(doc.data(), doc.id))
          .where((c) => c.projectId == projectId && c.pontoId == pontoId)
          .toList();
      comparisons.sort((a, b) => b.timestamp.compareTo(a.timestamp));
      return comparisons;
    });
  }

  static Future<bool> deleteComparison(String id) async {
    try {
      await _firestore.collection(_collectionName).doc(id).delete();
      return true;
    } catch (e) {
      print('Erro ao deletar comparação: $e');
      return false;
    }
  }
}

