import 'dart:typed_data';

import 'package:firebase_storage/firebase_storage.dart';

import '../core/constants/app_constants.dart';
import '../core/errors/app_exception.dart';

class StorageService {
  StorageService(this._storage);

  final FirebaseStorage _storage;

  Future<String> uploadDenunciaImagem({
    required String empresaId,
    required String denunciaId,
    required Uint8List bytes,
    required String contentType,
    required String fileExtension,
  }) async {
    if (bytes.length > AppConstants.maxImageBytes) {
      throw const AppException('Imagem muito grande (máx. 5 MB).');
    }
    if (!AppConstants.allowedImageMime.contains(contentType)) {
      throw const AppException('Tipo de arquivo não permitido. Use JPG, PNG ou WebP.');
    }
    final path = '${AppConstants.storageDenunciasPath}/$empresaId/$denunciaId.$fileExtension';
    final ref = _storage.ref().child(path);
    await ref.putData(
      bytes,
      SettableMetadata(
        contentType: contentType,
        customMetadata: <String, String>{
          'empresaId': empresaId,
          'denunciaId': denunciaId,
        },
      ),
    );
    return ref.getDownloadURL();
  }
}
