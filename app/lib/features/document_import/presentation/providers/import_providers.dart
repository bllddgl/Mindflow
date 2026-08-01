import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mindflow/features/document_import/data/parsers/parser_registry.dart';
import 'package:mindflow/features/document_import/data/repositories/document_repository_impl.dart';
import 'package:mindflow/features/document_import/domain/entities/reading_document.dart';
import 'package:mindflow/features/document_import/domain/repositories/document_repository.dart';
import 'package:mindflow/features/document_import/domain/usecases/import_document.dart';

final parserRegistryProvider = Provider<ParserRegistry>((ref) => ParserRegistry());

final documentRepositoryProvider = Provider<DocumentRepository>((ref) {
  return DocumentRepositoryImpl(parserRegistry: ref.watch(parserRegistryProvider));
});

final importDocumentUseCaseProvider = Provider<ImportDocument>((ref) {
  return ImportDocument(ref.watch(documentRepositoryProvider));
});

/// A file waiting to be imported after being opened via Android's "Open
/// with MindFlow" (handled in `app.dart`, outside any screen's widget
/// tree). `LibraryScreen` (always mounted, always the home route) picks
/// this up and imports it through the exact same [ImportController] the
/// "+" button uses -- so both paths get identical error handling and
/// navigation instead of "Open with" silently failing differently.
class PendingIncomingFile {
  final List<int> bytes;
  final String fileName;
  const PendingIncomingFile({required this.bytes, required this.fileName});
}

final pendingIncomingFileProvider = StateProvider<PendingIncomingFile?>((ref) => null);

/// Drives "pick a file -> parse -> save" from the Library screen.
/// `AsyncValue` gives loading/error UI states for free.
class ImportController extends StateNotifier<AsyncValue<ReadingDocument?>> {
  final ImportDocument _importDocument;
  final ParserRegistry _registry;

  ImportController(this._importDocument, this._registry) : super(const AsyncValue.data(null));

  Future<void> pickAndImport() async {
    state = const AsyncValue.loading();
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: _registry.allSupportedExtensions.toList(),
        withData: true, // ensures bytes are populated on every platform
      );

      if (result == null || result.files.isEmpty) {
        state = const AsyncValue.data(null);
        return;
      }

      final file = result.files.first;
      final bytes = file.bytes;
      if (bytes == null) {
        state = AsyncValue.error('Could not read file bytes for "${file.name}".', StackTrace.current);
        return;
      }

      await _import(bytes: bytes, fileName: file.name);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Same import logic as [pickAndImport], for a file that's already
  /// been supplied some other way (Android's "Open with", a future
  /// share-sheet, etc.) rather than picked via the file browser.
  Future<void> importBytes({required List<int> bytes, required String fileName}) async {
    state = const AsyncValue.loading();
    try {
      await _import(bytes: bytes, fileName: fileName);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> _import({required List<int> bytes, required String fileName}) async {
    final document = await _importDocument(bytes: bytes, fileName: fileName);
    state = AsyncValue.data(document);
  }

  void reset() => state = const AsyncValue.data(null);
}

final importControllerProvider =
    StateNotifierProvider<ImportController, AsyncValue<ReadingDocument?>>((ref) {
  return ImportController(ref.watch(importDocumentUseCaseProvider), ref.watch(parserRegistryProvider));
});
