import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:ses/core/utils/file_name_formatter.dart';
import 'package:ses/features/library/data/library_repository_impl.dart';
import 'package:ses/features/library/data/local/library_database.dart';
import 'package:ses/features/library/data/services/audio_storage_service.dart';
import 'package:ses/features/library/data/services/mp3_metadata_service.dart';
import 'package:ses/features/library/data/services/mp3_picker_service.dart';
import 'package:ses/features/library/domain/picked_audio_file.dart';

/// Builds a minimal valid ID3v2.3 + MPEG-1 Layer III byte payload for testing.
Uint8List _buildId3v2Mp3({
  required String title,
  required String artist,
  required String album,
}) {
  Uint8List textFrame(String id, String text) {
    final encoded = utf8.encode(text);
    // Encoding byte 0x03 = UTF-8 (supported by ID3 parsers; 0x00 ISO-8859-1
    // works reliably for ASCII in ID3v2.3 as well).
    final payload = Uint8List.fromList([0x00, ...encoded]);
    final size = payload.length;
    return Uint8List.fromList([
      ...ascii.encode(id),
      (size >> 24) & 0xFF,
      (size >> 16) & 0xFF,
      (size >> 8) & 0xFF,
      size & 0xFF,
      0x00,
      0x00,
      ...payload,
    ]);
  }

  final frames = <int>[
    ...textFrame('TIT2', title),
    ...textFrame('TPE1', artist),
    ...textFrame('TALB', album),
  ];

  final tagSize = frames.length;
  final header = <int>[
    0x49, 0x44, 0x33, // "ID3"
    0x03, 0x00, // ID3v2.3.0
    0x00, // flags
    (tagSize >> 21) & 0x7F,
    (tagSize >> 14) & 0x7F,
    (tagSize >> 7) & 0x7F,
    tagSize & 0x7F,
  ];

  // Minimal MPEG-1 Layer III 128kbps 44.1kHz frame (417 bytes).
  final mpegFrame = Uint8List(417);
  mpegFrame[0] = 0xFF;
  mpegFrame[1] = 0xFB;
  mpegFrame[2] = 0x90;
  mpegFrame[3] = 0x00;

  return Uint8List.fromList([...header, ...frames, ...mpegFrame]);
}

PickedAudioFile _memoryPickedFile({
  required String name,
  required Uint8List bytes,
  String? extension,
}) {
  return PickedAudioFile(
    name: name,
    extension: extension,
    size: bytes.length,
    openRead: () => Stream.value(bytes),
  );
}

class _FakePicker implements AudioFilePicker {
  _FakePicker(this.nextResult);

  List<PickedAudioFile> nextResult;
  bool clearedTemp = false;

  @override
  Future<List<PickedAudioFile>> pickMp3Files() async => nextResult;

  @override
  Future<void> clearTemporaryFiles() async {
    clearedTemp = true;
  }
}

void main() {
  sqfliteFfiInit();

  late Directory tempDir;
  late String dbPath;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('sonicflow_day3_test_');
    dbPath = p.join(tempDir.path, 'sonicflow_test.db');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  LibraryRepositoryImpl createRepo({AudioFilePicker? picker}) {
    return LibraryRepositoryImpl(
      database: LibraryDatabase(
        factory: databaseFactoryFfi,
        customDatabasePath: dbPath,
      ),
      picker: picker ?? _FakePicker(const []),
      storage: AudioStorageService(rootDirectoryProvider: () async => tempDir),
      metadataService: const Mp3MetadataService(useIsolate: false),
    );
  }

  test('imports tagged MP3, persists to permanent storage and SQLite across restart',
      () async {
    final mp3Bytes = _buildId3v2Mp3(
      title: 'Midnight Drive',
      artist: 'Luna Park',
      album: 'Afterglow',
    );
    final picker = _FakePicker([
      _memoryPickedFile(
        name: 'midnight_drive.mp3',
        extension: 'mp3',
        bytes: mp3Bytes,
      ),
    ]);

    final repo = createRepo(picker: picker);
    final result = await repo.pickAndImportMp3Files();

    expect(result.cancelled, isFalse);
    expect(result.addedCount, 1);
    expect(result.duplicateCount, 0);
    expect(result.failedCount, 0);
    expect(picker.clearedTemp, isTrue);

    final added = result.addedSongs.first;
    expect(added.title, 'Midnight Drive');
    expect(added.artist, 'Luna Park');
    expect(added.album, 'Afterglow');
    expect(added.fileName, 'midnight_drive.mp3');
    expect(await File(added.filePath).exists(), isTrue);

    // Simulate closing and restarting the application.
    await repo.close();
    final restartedRepo = createRepo();
    final reloaded = await restartedRepo.getAllSongs();

    expect(reloaded, hasLength(1));
    expect(reloaded.first.title, 'Midnight Drive');
    expect(reloaded.first.artist, 'Luna Park');
    expect(reloaded.first.filePath, added.filePath);
    expect(reloaded.first.isMissingFile, isFalse);

    await restartedRepo.close();
  });

  test('falls back cleanly when MP3 has no metadata tags', () async {
    final rawBytes = Uint8List.fromList(List<int>.generate(512, (i) => i % 251));
    final repo = createRepo();

    final result = await repo.importFiles([
      _memoryPickedFile(
        name: '01_gece_yolculugu.mp3',
        extension: 'mp3',
        bytes: rawBytes,
      ),
    ]);

    expect(result.addedCount, 1);
    final song = result.addedSongs.first;
    expect(song.title, '01 gece yolculugu');
    expect(song.artist, FileNameFormatter.unknownArtist);
    expect(song.album, FileNameFormatter.unknownAlbum);
    expect(song.coverPath, isNull);

    await repo.close();
  });

  test('prevents duplicate entries by content hash even under a new filename',
      () async {
    final mp3Bytes = _buildId3v2Mp3(
      title: 'Sessiz Liman',
      artist: 'Derin Akustik',
      album: 'Kiyi',
    );
    final repo = createRepo();

    final first = await repo.importFiles([
      _memoryPickedFile(name: 'track_a.mp3', extension: 'mp3', bytes: mp3Bytes),
    ]);
    final second = await repo.importFiles([
      _memoryPickedFile(name: 'track_copy.mp3', extension: 'mp3', bytes: mp3Bytes),
    ]);

    expect(first.addedCount, 1);
    expect(second.addedCount, 0);
    expect(second.duplicateCount, 1);

    final all = await repo.getAllSongs();
    expect(all, hasLength(1));

    await repo.close();
  });

  test('handles cancellation, unsupported extensions, empty files, and missing files',
      () async {
    final emptyPicker = _FakePicker(const []);
    final repo = createRepo(picker: emptyPicker);

    // Picker cancelled.
    final cancelled = await repo.pickAndImportMp3Files();
    expect(cancelled.cancelled, isTrue);
    expect(cancelled.toFeedbackMessage(), isNull);

    // Unsupported and empty files skipped cleanly alongside valid MP3.
    final validBytes = _buildId3v2Mp3(
      title: 'Kuzey Isigi',
      artist: 'Aurora Band',
      album: 'Polar',
    );
    final mixed = await repo.importFiles([
      _memoryPickedFile(
        name: 'notes.txt',
        extension: 'txt',
        bytes: Uint8List.fromList([1, 2, 3]),
      ),
      _memoryPickedFile(
        name: 'corrupt.mp3',
        extension: 'mp3',
        bytes: Uint8List(0),
      ),
      _memoryPickedFile(
        name: 'kuzey.mp3',
        extension: 'mp3',
        bytes: validBytes,
      ),
    ]);

    expect(mixed.addedCount, 1);
    expect(mixed.unsupportedCount, 1);
    expect(mixed.failedCount, 1);

    // Delete backing file to simulate missing file on disk.
    final imported = mixed.addedSongs.first;
    await File(imported.filePath).delete();

    expect(await repo.fileExists(imported), isFalse);
    final reloaded = await repo.getAllSongs();
    expect(reloaded.first.isMissingFile, isTrue);

    // Delete song from library cleanly.
    await repo.deleteSong(reloaded.first);
    expect(await repo.getAllSongs(), isEmpty);

    await repo.close();
  });
}
