import 'package:flutter/foundation.dart';
import 'dart:async';
import 'dart:io';
import '../models/project.dart';
import '../services/project_service.dart';
import '../services/image_service.dart';
import '../services/firebase_storage_service.dart';

class ProjectProvider extends ChangeNotifier {
  List<Project> _projects = [];
  bool _isLoading = false;
  String? _currentUserId;
  StreamSubscription<List<Project>>? _projectsSubscription;

  List<Project> get projects => _projects;
  bool get isLoading => _isLoading;
  String? get currentUserId => _currentUserId;

  void initialize(String userId) {
    if (_currentUserId != userId) {
      _currentUserId = userId;
      _listenToProjects();
    }
  }

  void _listenToProjects() {
    if (_currentUserId == null) return;

    _projectsSubscription?.cancel();
    _projectsSubscription = ProjectService.getProjectsStream(_currentUserId!)
        .listen(
      (projects) {
        _projects = projects;
        notifyListeners();
      },
      onError: (error) {
        print('Erro ao escutar projetos: $error');
        _projects = [];
        notifyListeners();
      },
    );
  }

  Future<void> loadProjects() async {
    if (_currentUserId == null) return;

    _isLoading = true;
    notifyListeners();

    try {
      _projects = await ProjectService.getProjects(_currentUserId!);
    } catch (e) {
      print('Erro ao carregar projetos: $e');
      _projects = [];
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> addProject({
    required String name,
    required String description,
    required String location,
    required DateTime startDate,
    ProjectStatus status = ProjectStatus.planning,
    List<File>? imageFiles,
  }) async {
    if (_currentUserId == null) {
      return false;
    }

    try {
      _isLoading = true;
      notifyListeners();

      List<String> imageUrls = [];
      if (imageFiles != null && imageFiles.isNotEmpty) {
        imageUrls = await ImageService.uploadMultipleImagesToFirebase(
          images: imageFiles,
          userId: _currentUserId!,
          projectId: ProjectService.generateProjectId(),
        );
      }

      final project = ProjectService.createProject(
        userId: _currentUserId!,
        name: name,
        description: description,
        location: location,
        startDate: startDate,
        status: status,
        imageUrls: imageUrls,
      );

      final success = await ProjectService.saveProject(project);
      return success;
    } catch (e) {
      print('Erro ao adicionar projeto: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> updateProject(Project project) async {
    try {
      final success = await ProjectService.updateProject(project);
      return success;
    } catch (e) {
      print('Erro ao atualizar projeto: $e');
      return false;
    }
  }

  Future<bool> deleteProject(String id) async {
    try {
      final projectToDelete = _projects.where((p) => p.id == id).firstOrNull;
      
      if (projectToDelete == null) {
        return false;
      }

      if (_currentUserId != null && projectToDelete.imageUrls.isNotEmpty) {
        await FirebaseStorageService.deleteMultipleImages(projectToDelete.imageUrls);
      }

      final success = await ProjectService.deleteProject(id, projectToDelete.userId);
      return success;
    } catch (e) {
      print('Erro ao deletar projeto: $e');
      return false;
    }
  }

  Project? getProjectById(String id) {
    return _projects.where((project) => project.id == id).firstOrNull;
  }

  List<Project> getProjectsByStatus(ProjectStatus status) {
    return _projects.where((project) => project.status == status).toList();
  }

  int getProjectCountByStatus(ProjectStatus status) {
    return _projects.where((project) => project.status == status).length;
  }

  int get totalProjects => _projects.length;
  int get activeProjects => getProjectCountByStatus(ProjectStatus.inProgress);
  int get completedProjects => getProjectCountByStatus(ProjectStatus.completed);
  int get planningProjects => getProjectCountByStatus(ProjectStatus.planning);

  Future<bool> addImagesToProject(String projectId, List<File> imageFiles) async {
    if (_currentUserId == null) return false;

    try {
      final project = getProjectById(projectId);
      if (project == null) return false;

      _isLoading = true;
      notifyListeners();

      final newImageUrls = await ImageService.uploadMultipleImagesToFirebase(
        images: imageFiles,
        userId: _currentUserId!,
        projectId: projectId,
      );

      final updatedProject = project.copyWith(
        imageUrls: [...project.imageUrls, ...newImageUrls],
        updatedAt: DateTime.now(),
      );

      final success = await ProjectService.updateProject(updatedProject);
      return success;
    } catch (e) {
      print('Erro ao adicionar imagens ao projeto: $e');
      return false;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<bool> removeImageFromProject(String projectId, String imageUrl) async {
    try {
      final project = getProjectById(projectId);
      if (project == null) return false;

      await FirebaseStorageService.deleteImage(imageUrl);

      final updatedImageUrls = project.imageUrls.where((url) => url != imageUrl).toList();
      final updatedProject = project.copyWith(
        imageUrls: updatedImageUrls,
        updatedAt: DateTime.now(),
      );

      final success = await ProjectService.updateProject(updatedProject);
      return success;
    } catch (e) {
      print('Erro ao remover imagem do projeto: $e');
      return false;
    }
  }

  void clearProjects() {
    _projectsSubscription?.cancel();
    _projects = [];
    _currentUserId = null;
    _isLoading = false;
    notifyListeners();
  }

  @override
  void dispose() {
    _projectsSubscription?.cancel();
    super.dispose();
  }
}
