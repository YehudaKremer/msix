import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:cli_util/cli_logging.dart';
import 'package:get_it/get_it.dart';
import 'method_extensions.dart';
import 'configuration.dart';

/// Use the makeappx.exe tool to generate manifest file
class MakeAppx {
  final Logger _logger = GetIt.I<Logger>();
  final Configuration _config = GetIt.I<Configuration>();

  Future<void> pack() async {
    _logger.trace('packing');

    String makeAppxPath = p.join(_config.msixToolkitPath, 'makeappx.exe');

    // ignore: avoid_single_cascade_in_expression_statements
    await Process.run(makeAppxPath, [
      'pack',
      '/v',
      '/o',
      '/d',
      _config.buildFilesFolder,
      '/p',
      _config.msixPath
    ])
      ..exitOnError();
  }

  /// Bundles the msix files of [Configuration.bundleMsixFiles] into one
  /// `.msixbundle` file at [Configuration.msixBundlePath].
  Future<void> bundle() async {
    _logger.trace('bundling');

    if (_config.bundleMsixFiles.isEmpty) {
      throw 'no msix files to bundle, check "msix_config: bundle_msix_files" at pubspec.yaml';
    }
    for (final msixFile in _config.bundleMsixFiles) {
      if (!await File(msixFile).exists()) {
        throw 'The msix file not found in: $msixFile, check "msix_config: bundle_msix_files" at pubspec.yaml';
      }
    }

    String makeAppxPath = p.join(_config.msixToolkitPath, 'makeappx.exe');

    // makeappx bundles a folder, and the msix files may share a file name
    final bundleFolder = await Directory.systemTemp.createTemp('msix_bundle');
    try {
      int index = 0;
      for (final msixFile in _config.bundleMsixFiles) {
        await File(msixFile).copy(
            p.join(bundleFolder.path, '${index++}_${p.basename(msixFile)}'));
      }

      // ignore: avoid_single_cascade_in_expression_statements
      await Process.run(makeAppxPath, [
        'bundle',
        '/v',
        '/o',
        '/bv',
        _config.msixVersion!,
        '/d',
        bundleFolder.path,
        '/p',
        _config.msixBundlePath
      ])
        ..exitOnError();
    } finally {
      await bundleFolder.deleteIfExists(recursive: true);
    }
  }
}
