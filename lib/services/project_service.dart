import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/project.dart';
import 'firebase_storage_service.dart';

class ProjectService {
  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static const String _collectionName = 'projects';

  static Future<List<Project>> getProjects(String userId) async {
    try {
      final ownerSnapshot = await _firestore
          .collection(_collectionName)
          .where('userId', isEqualTo: userId)
          .get();

      final assignedSnapshot = await _firestore
          .collection(_collectionName)
          .where('assignedUsers', arrayContains: userId)
          .get();

      final allDocs = <String, Project>{};
      
      for (var doc in ownerSnapshot.docs) {
        final project = Project.fromFirestore(doc.data() as Map<String, dynamic>, doc.id);
        allDocs[project.id] = project;
      }
      
      for (var doc in assignedSnapshot.docs) {
        final project = Project.fromFirestore(doc.data() as Map<String, dynamic>, doc.id);
        allDocs[project.id] = project;
      }

      final projects = allDocs.values.toList();
      projects.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      
      return projects;
    } catch (e) {
      print('Erro ao carregar projetos: $e');
      return [];
    }
  }

  static Stream<List<Project>> getProjectsStream(String userId) {
    final ownerStream = _firestore
        .collection(_collectionName)
        .where('userId', isEqualTo: userId)
        .snapshots();

    final assignedStream = _firestore
        .collection(_collectionName)
        .where('assignedUsers', arrayContains: userId)
        .snapshots();

    final controller = StreamController<List<Project>>();
    final allProjects = <String, Project>{};
    
    void updateProjects() {
      final projects = allProjects.values.toList();
      projects.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      controller.add(projects);
    }

    StreamSubscription<QuerySnapshot>? ownerSub;
    StreamSubscription<QuerySnapshot>? assignedSub;

    ownerSub = ownerStream.listen((snapshot) {
      for (var doc in snapshot.docs) {
        final project = Project.fromFirestore(doc.data() as Map<String, dynamic>, doc.id);
        allProjects[project.id] = project;
      }
      updateProjects();
    });

    assignedSub = assignedStream.listen((snapshot) {
      for (var doc in snapshot.docs) {
        final project = Project.fromFirestore(doc.data() as Map<String, dynamic>, doc.id);
        allProjects[project.id] = project;
      }
      updateProjects();
    });

    controller.onCancel = () {
      ownerSub?.cancel();
      assignedSub?.cancel();
    };

    return controller.stream;
  }

  static Future<Project?> getProject(String id) async {
    try {
      final DocumentSnapshot doc = await _firestore
          .collection(_collectionName)
          .doc(id)
          .get();

      if (doc.exists) {
        return Project.fromFirestore(doc.data() as Map<String, dynamic>, doc.id);
      }
      return null;
    } catch (e) {
      print('Erro ao buscar projeto: $e');
      return null;
    }
  }

  static Future<bool> saveProject(Project project) async {
    try {
      await _firestore
          .collection(_collectionName)
          .doc(project.id)
          .set(project.toFirestore());
      return true;
    } catch (e) {
      print('Erro ao salvar projeto: $e');
      return false;
    }
  }

  static Future<bool> deleteProject(String id, String userId) async {
    try {
      try {
        final comparisonsSnapshot = await _firestore
            .collection('image_comparisons')
            .where('projectId', isEqualTo: id)
            .where('userId', isEqualTo: userId)
            .get();
        
        for (var doc in comparisonsSnapshot.docs) {
          try {
            final comparison = doc.data();
            if (comparison['baseImageUrl'] != null) {
              try {
                await FirebaseStorageService.deleteImage(comparison['baseImageUrl']);
              } catch (e) {
                // Ignorar se imagem já não existir
              }
            }
            if (comparison['comparedImageUrl'] != null) {
              try {
                await FirebaseStorageService.deleteImage(comparison['comparedImageUrl']);
              } catch (e) {
                // Ignorar se imagem já não existir
              }
            }
            await doc.reference.delete();
          } catch (e) {
            // Continuar mesmo se houver erro
          }
        }
      } catch (e) {
        // Continuar mesmo se houver erro
      }

      try {
        final registrosSnapshot = await _firestore
            .collection('registros_obra')
            .where('projectId', isEqualTo: id)
            .where('userId', isEqualTo: userId)
            .get();
        
        for (var doc in registrosSnapshot.docs) {
          try {
            final registro = doc.data();
            if (registro['imageUrl'] != null) {
              try {
                await FirebaseStorageService.deleteImage(registro['imageUrl']);
              } catch (e) {
                // Ignorar se imagem já não existir
              }
            }
            await doc.reference.delete();
          } catch (e) {
            // Continuar mesmo se houver erro
          }
        }
      } catch (e) {
        // Continuar mesmo se houver erro
      }

      try {
        await _firestore.collection(_collectionName).doc(id).delete();
      } catch (e) {
        throw e;
      }

      return true;
    } catch (e) {
      print('Erro ao deletar projeto: $e');
      return false;
    }
  }

  static String generateProjectId() {
    return DateTime.now().millisecondsSinceEpoch.toString();
  }

  static Project createProject({
    required String userId,
    required String name,
    required String description,
    required String location,
    required DateTime startDate,
    ProjectStatus status = ProjectStatus.planning,
    List<String>? imageUrls,
    String? baseImageUrl,
    String? baseImageRegistroId,
  }) {
    final id = generateProjectId();
    final now = DateTime.now();

    return Project(
      id: id,
      userId: userId,
      name: name,
      description: description,
      location: location,
      startDate: startDate,
      status: status,
      imageUrls: imageUrls ?? [],
      baseImageUrl: baseImageUrl,
      baseImageRegistroId: baseImageRegistroId,
      createdAt: now,
      updatedAt: now,
    );
  }

  static Future<bool> updateProject(Project project) async {
    try {
      final updatedProject = project.copyWith(updatedAt: DateTime.now());
      return await saveProject(updatedProject);
    } catch (e) {
      print('Erro ao atualizar projeto: $e');
      return false;
    }
  }

  static Future<List<Project>> getProjectsByStatus(String userId, ProjectStatus status) async {
    try {
      final QuerySnapshot snapshot = await _firestore
          .collection(_collectionName)
          .where('userId', isEqualTo: userId)
          .where('status', isEqualTo: status.key)
          .get();

      return snapshot.docs.map((doc) {
        return Project.fromFirestore(doc.data() as Map<String, dynamic>, doc.id);
      }).toList();
    } catch (e) {
      print('Erro ao buscar projetos por status: $e');
      return [];
    }
  }

  static Future<int> getProjectCountByStatus(String userId, ProjectStatus status) async {
    try {
      final projects = await getProjects(userId);
      return projects.where((p) => p.status == status).length;
    } catch (e) {
      print('Erro ao contar projetos por status: $e');
      return 0;
    }
  }

  static Future<bool> addUserToProject(String projectId, String userId) async {
    try {
      final project = await getProject(projectId);
      if (project == null) return false;

      if (project.assignedUsers.contains(userId)) {
        return true;
      }

      final updatedAssignedUsers = [...project.assignedUsers, userId];
      final updatedProject = project.copyWith(
        assignedUsers: updatedAssignedUsers,
        updatedAt: DateTime.now(),
      );

      return await saveProject(updatedProject);
    } catch (e) {
      print('Erro ao adicionar usuário ao projeto: $e');
      return false;
    }
  }

  static Future<bool> removeUserFromProject(String projectId, String userId) async {
    try {
      final project = await getProject(projectId);
      if (project == null) return false;

      final updatedAssignedUsers = project.assignedUsers.where((uid) => uid != userId).toList();
      final updatedProject = project.copyWith(
        assignedUsers: updatedAssignedUsers,
        updatedAt: DateTime.now(),
      );

      return await saveProject(updatedProject);
    } catch (e) {
      print('Erro ao remover usuário do projeto: $e');
      return false;
    }
  }
}
