import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import '../models/studio_models.dart';

/// Persists Brushly canvases locally inside app storage (NO folders),
/// and exports finished artworks directly into Android Pictures/Brushly via MediaStore.
class BrushlyStorage {
  static const MethodChannel _galleryChannel = MethodChannel('com.brushly.app/gallery');

  static Future<Directory> _rootDir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory('${docs.path}/brushly_canvases');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static Future<File> _indexFile() async {
    final dir = await _rootDir();
    return File('${dir.path}/projects_index.json');
  }

  static Future<Directory> _projectDir(String projectId) async {
    final dir = await _rootDir();
    final pDir = Directory('${dir.path}/$projectId');
    if (!await pDir.exists()) {
      await pDir.create(recursive: true);
    }
    return pDir;
  }

  static Future<List<ProjectMeta>> listProjects() async {
    try {
      final file = await _indexFile();
      if (!await file.exists()) return [];
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map((e) => ProjectMeta.fromJson(e as Map<String, dynamic>))
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    } catch (_) {
      return [];
    }
  }

  static Future<void> saveProjectsIndex(List<ProjectMeta> projects) async {
    final file = await _indexFile();
    await file.writeAsString(
      jsonEncode(projects.map((p) => p.toJson()).toList()),
    );
  }

  static Future<void> deleteProject(String projectId) async {
    final dir = await _rootDir();
    final pDir = Directory('${dir.path}/$projectId');
    if (await pDir.exists()) {
      await pDir.delete(recursive: true);
    }
    final all = await listProjects();
    all.removeWhere((p) => p.id == projectId);
    await saveProjectsIndex(all);
  }

  static Future<String> saveProjectSnapshot({
    required ProjectMeta meta,
    required List<StudioLayer> layers,
    required Uint8List thumbnailBytes,
  }) async {
    final pDir = await _projectDir(meta.id);
    final thumbFile = File('${pDir.path}/thumbnail.png');
    await thumbFile.writeAsBytes(thumbnailBytes);

    final layerRecords = <Map<String, dynamic>>[];
    for (var i = 0; i < layers.length; i++) {
      final layer = layers[i];
      final layerPath = '${pDir.path}/layer_${layer.id}.png';
      if (layer.image != null) {
        final data = await layer.image!.toByteData(format: ui.ImageByteFormat.png);
        if (data != null) {
          await File(layerPath).writeAsBytes(data.buffer.asUint8List());
        }
      }
      layerRecords.add({
        'id': layer.id,
        'name': layer.name,
        'visible': layer.visible,
        'opacity': layer.opacity,
        'blendModeId': layer.blendModeId,
        'clippingMask': layer.clippingMask,
        'alphaLock': layer.alphaLock,
        'offsetX': layer.offsetX,
        'offsetY': layer.offsetY,
        'scale': layer.scale,
        'rotation': layer.rotation,
        'path': layerPath,
      });
    }

    final manifest = File('${pDir.path}/layers.json');
    await manifest.writeAsString(jsonEncode(layerRecords));

    meta.thumbnailPath = thumbFile.path;
    meta.layerCount = layers.length;
    meta.updatedAt = DateTime.now().millisecondsSinceEpoch;

    final all = await listProjects();
    final idx = all.indexWhere((p) => p.id == meta.id);
    if (idx >= 0) {
      all[idx] = meta;
    } else {
      all.insert(0, meta);
    }
    await saveProjectsIndex(all);
    return thumbFile.path;
  }

  static Future<List<StudioLayer>> loadLayers(String projectId) async {
    try {
      final pDir = await _projectDir(projectId);
      final manifest = File('${pDir.path}/layers.json');
      if (!await manifest.exists()) return [];
      final decoded = jsonDecode(await manifest.readAsString()) as List<dynamic>;
      final loaded = <StudioLayer>[];
      for (final raw in decoded) {
        final map = raw as Map<String, dynamic>;
        ui.Image? img;
        final path = map['path'] as String?;
        if (path != null) {
          final f = File(path);
          if (await f.exists()) {
            final bytes = await f.readAsBytes();
            final codec = await ui.instantiateImageCodec(bytes);
            final frame = await codec.getNextFrame();
            img = frame.image;
          }
        }
        loaded.add(
          StudioLayer(
            id: map['id'] as String,
            name: map['name'] as String? ?? 'Layer',
            visible: map['visible'] as bool? ?? true,
            opacity: (map['opacity'] as num?)?.toDouble() ?? 1.0,
            blendModeId: map['blendModeId'] as String? ?? 'normal',
            clippingMask: map['clippingMask'] as bool? ?? false,
            alphaLock: map['alphaLock'] as bool? ?? false,
            image: img,
            offsetX: (map['offsetX'] as num?)?.toDouble() ?? 0,
            offsetY: (map['offsetY'] as num?)?.toDouble() ?? 0,
            scale: (map['scale'] as num?)?.toDouble() ?? 1.0,
            rotation: (map['rotation'] as num?)?.toDouble() ?? 0.0,
          ),
        );
      }
      return loaded;
    } catch (_) {
      return [];
    }
  }

  static Future<ProjectMeta?> duplicateProject(ProjectMeta source) async {
    final newId = 'proj_${DateTime.now().millisecondsSinceEpoch}';
    final srcDir = await _projectDir(source.id);
    final dstDir = await _projectDir(newId);

    String? newThumb;
    if (source.thumbnailPath != null && await File(source.thumbnailPath!).exists()) {
      final dstThumb = File('${dstDir.path}/thumbnail.png');
      await File(source.thumbnailPath!).copy(dstThumb.path);
      newThumb = dstThumb.path;
    }

    final srcLayers = File('${srcDir.path}/layers.json');
    if (await srcLayers.exists()) {
      final decoded = jsonDecode(await srcLayers.readAsString()) as List<dynamic>;
      final copiedRecords = <Map<String, dynamic>>[];
      for (final raw in decoded) {
        final m = Map<String, dynamic>.from(raw as Map<String, dynamic>);
        final oldPath = m['path'] as String?;
        if (oldPath != null && await File(oldPath).exists()) {
          final fileName = oldPath.split('/').last;
          final newPath = '${dstDir.path}/$fileName';
          await File(oldPath).copy(newPath);
          m['path'] = newPath;
        }
        copiedRecords.add(m);
      }
      await File('${dstDir.path}/layers.json').writeAsString(jsonEncode(copiedRecords));
    }

    final copy = ProjectMeta(
      id: newId,
      title: '${source.title} Copy',
      width: source.width,
      height: source.height,
      dpi: source.dpi,
      layerCount: source.layerCount,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      thumbnailPath: newThumb,
    );
    final all = await listProjects();
    all.insert(0, copy);
    await saveProjectsIndex(all);
    return copy;
  }

  /// Directly saves exported artwork into Android Photos (`Pictures/Brushly`).
  /// When [mimeType] is `image/jpeg`, native Kotlin compresses the PNG bytes at [jpegQuality].
  static Future<String> saveToAndroidPhotos({
    required Uint8List bytes,
    required String fileName,
    String mimeType = 'image/png',
    int jpegQuality = 90,
  }) async {
    final result = await _galleryChannel.invokeMethod<String>(
      'saveImageToPhotos',
      {
        'bytes': bytes,
        'fileName': fileName,
        'mimeType': mimeType,
        'jpegQuality': jpegQuality,
      },
    );
    return result ?? 'Pictures/Brushly/$fileName';
  }
}
