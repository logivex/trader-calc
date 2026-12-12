/// The system's save and open dialogs for the journal's CSV file, behind an
/// interface so that tests need no dialog.
library;

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Both methods may throw when the dialog or the file fails.
abstract interface class JournalFiles {
  /// Writes [bytes] where the user says. `false` when they cancel.
  Future<bool> save({
    required String fileName,
    required Uint8List bytes,
    required String dialogTitle,
  });

  /// The content of the CSV file the user picks, `null` when they cancel.
  Future<Uint8List?> open({required String dialogTitle});
}

/// [JournalFiles] through `file_picker`, which writes the file itself on
/// Windows, macOS, Linux (XDG desktop portal) and Android.
class PickerJournalFiles implements JournalFiles {
  const PickerJournalFiles();

  @override
  Future<bool> save({
    required String fileName,
    required Uint8List bytes,
    required String dialogTitle,
  }) async {
    final saved = await FilePicker.saveFile(
      fileName: fileName,
      bytes: bytes,
      mimeType: 'text/csv',
      dialogTitle: dialogTitle,
    );
    return saved != null;
  }

  @override
  Future<Uint8List?> open({required String dialogTitle}) async {
    final file = await FilePicker.pickFile(
      dialogTitle: dialogTitle,
      type: FileType.custom,
      allowedExtensions: const ['csv'],
    );
    return file?.readAsBytes();
  }
}

final journalFilesProvider =
    Provider<JournalFiles>((ref) => const PickerJournalFiles());
