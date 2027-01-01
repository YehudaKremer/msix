import 'dart:io';
import 'package:msix/src/context_menu_configuration.dart';
import 'package:path/path.dart' as p;
import 'package:cli_util/cli_logging.dart';
import 'package:get_it/get_it.dart';
import 'package:msix/src/configuration.dart';
import 'package:test/test.dart';

var tempFolderPath = p.join('test', 'runner', 'configuration_temp');
var yamlTestPath = p.join(tempFolderPath, 'test.yaml');

void main() {
  late Configuration config;
  const yamlContent = '''

name: testAppName

msix_config:  
  ''';

  setUp(() async {
    GetIt.I.registerSingleton<Logger>(Logger.verbose());

    config = Configuration([])
      ..pubspecYamlPath = yamlTestPath
      ..buildFilesFolder = tempFolderPath;

    GetIt.I.registerSingleton<Configuration>(config);

    await Directory(tempFolderPath).create(recursive: true);
  });

  tearDown(() async {
    GetIt.I.reset();

    if (await Directory(tempFolderPath).exists()) {
      await Directory(tempFolderPath).delete(recursive: true);
    }
  });

  group('app name:', () {
    test('valid app name', () async {
      await File(yamlTestPath).writeAsString('name: testAppName123');
      await config.getConfigValues();
      expect(config.appName, 'testAppName123');
    });

    test('with out app name', () async {
      await File(yamlTestPath).writeAsString('name:');
      await config.getConfigValues();
      await expectLater(
          config.validateConfigValues,
          throwsA(predicate(
              (String error) => error.contains('App name is empty'))));
    });

    test('with out app name property', () async {
      await File(yamlTestPath).writeAsString('description:');
      await config.getConfigValues();
      await expectLater(
          config.validateConfigValues,
          throwsA(predicate(
              (String error) => error.contains('App name is empty'))));
    });
  });

  test('valid description', () async {
    await File(yamlTestPath)
        .writeAsString('description: description123$yamlContent');
    await config.getConfigValues();
    expect(config.appDescription, 'description123');
  });

  group('msix version:', () {
    test('valid version in yaml', () async {
      await File(yamlTestPath)
          .writeAsString('${yamlContent}msix_version: 1.2.3.4');
      await config.getConfigValues();
      expect(config.msixVersion, '1.2.3.4');
    });

    test('invalid version letter in yaml', () async {
      await File(yamlTestPath)
          .writeAsString('${yamlContent}msix_version: 1.s.3.4');
      await config.getConfigValues();
      await expectLater(
          config.validateConfigValues,
          throwsA(predicate((String error) =>
              error.contains('msix version can be only in this format'))));
    });

    test('invalid version space in yaml', () async {
      await File(yamlTestPath)
          .writeAsString('${yamlContent}msix_version: 1.s. 3.4');
      await config.getConfigValues();
      await expectLater(
          config.validateConfigValues,
          throwsA(predicate((String error) =>
              error.contains('msix version can be only in this format'))));
    });

    test('valid version in long argument', () async {
      await File(yamlTestPath).writeAsString(yamlContent);
      var customConfig = Configuration(['--version', '1.2.3.4'])
        ..pubspecYamlPath = yamlTestPath
        ..buildFilesFolder = tempFolderPath;
      await customConfig.getConfigValues();
      expect(customConfig.msixVersion, '1.2.3.4');
    });

    test('invalid version letter in long argument', () async {
      await File(yamlTestPath).writeAsString(yamlContent);
      var customConfig = Configuration(['--version', '1.s.3.4'])
        ..pubspecYamlPath = yamlTestPath
        ..buildFilesFolder = tempFolderPath;
      await customConfig.getConfigValues();
      await expectLater(
          customConfig.validateConfigValues,
          throwsA(predicate((String error) =>
              error.contains('msix version can be only in this format'))));
    });

    test('setting version with old -v options', () async {
      await File(yamlTestPath).writeAsString(yamlContent);
      var customConfig = Configuration(['-v', '1.2.3.4'])
        ..pubspecYamlPath = yamlTestPath
        ..buildFilesFolder = tempFolderPath;
      await customConfig.getConfigValues();
      expect(config.msixVersion, isNull);
    });

    test('fallback to pubspec version', () async {
      await File(yamlTestPath).writeAsString(
        'name: testAppWithVersion\n'
        'version: 1.1.3',
      );
      await config.getConfigValues();
      expect(config.msixVersion, equals('1.1.3.0'));
    });

    test('ignores extra semver info in pubspec version', () async {
      await File(yamlTestPath).writeAsString(
        'name: testAppWithVersion\n'
        'version: 0.8.13-alpha.1+2000-01-01',
      );
      await config.getConfigValues();
      expect(config.msixVersion, equals('0.8.13.0'));
    });

    test('puts version null on invalid semver', () async {
      await File(yamlTestPath).writeAsString(
        'name: invalidSemverApp\n'
        'version: 0.8.13a',
      );
      await config.getConfigValues();
      expect(config.msixVersion, isNull);
    });

    test('no version provided - null then maps to 1.0.0.0', () async {
      await File(yamlTestPath).writeAsString(yamlContent);
      await config.getConfigValues();
      expect(config.msixVersion, isNull);
      await config.validateConfigValues();
      expect(config.msixVersion, equals('1.0.0.0'));
    });
  });

  group('certificate:', () {
    test('exited certificate path with password', () async {
      var pfxTestPath = p.join(tempFolderPath, 'test.pfx');
      await File(pfxTestPath).create();
      await File(yamlTestPath)
          .writeAsString('''${yamlContent}certificate_path: $pfxTestPath  
  certificate_password: 1234''');
      await config.getConfigValues();
      expect(config.certificatePath, pfxTestPath);
    });

    test('invalid certificate path', () async {
      await File(yamlTestPath).writeAsString(
          '${yamlContent}certificate_path: $tempFolderPath/test123.pfx');
      await config.getConfigValues();
      await expectLater(
          config.validateConfigValues,
          throwsA(predicate((String error) =>
              error.contains('The file certificate not found in'))));
    });

    test('certificate without password', () async {
      var pfxTestPath = p.join(tempFolderPath, 'test.pfx');
      await File(pfxTestPath).create();
      await File(yamlTestPath)
          .writeAsString('${yamlContent}certificate_path: $pfxTestPath');
      await config.getConfigValues();
      await expectLater(
          config.validateConfigValues,
          throwsA(predicate((String error) =>
              error.contains('Certificate password is empty'))));
    });
  });

  group('bundle:', () {
    test('msix files from yaml', () async {
      await File(yamlTestPath).writeAsString(
          '${yamlContent}bundle_msix_files: x64/app.msix, arm64/app.msix');
      await config.getConfigValues();

      expect(config.bundleMsixFiles, ['x64/app.msix', 'arm64/app.msix']);
    });

    test('msix files from argument', () async {
      await File(yamlTestPath).writeAsString(yamlContent);
      config = Configuration(['--bundle-msix-files', 'a.msix,b.msix'])
        ..pubspecYamlPath = yamlTestPath
        ..buildFilesFolder = tempFolderPath;
      await config.getConfigValues();

      expect(config.bundleMsixFiles, ['a.msix', 'b.msix']);
    });

    test('bundle path uses the output name', () async {
      await File(yamlTestPath).writeAsString(
          '${yamlContent}output_path: out\n  output_name: myapp');
      await config.getConfigValues();

      expect(config.msixBundlePath, p.join('out', 'myapp.msixbundle'));
    });
  });

  group('architectures and bundle:', () {
    test('architectures from yaml list', () async {
      await File(yamlTestPath).writeAsString(
          '${yamlContent}architectures: [x64, arm64]\n  bundle: true');
      await config.getConfigValues();

      expect(config.architectures, ['x64', 'arm64']);
      expect(config.bundle, isTrue);
    });

    test('architectures from yaml string', () async {
      await File(yamlTestPath)
          .writeAsString('${yamlContent}architectures: x64, arm64');
      await config.getConfigValues();

      expect(config.architectures, ['x64', 'arm64']);
      expect(config.bundle, isFalse);
    });

    test('architectures and bundle from arguments', () async {
      await File(yamlTestPath).writeAsString(yamlContent);
      config = Configuration(['--architectures', 'arm64,x64', '--bundle'])
        ..pubspecYamlPath = yamlTestPath
        ..buildFilesFolder = tempFolderPath;
      await config.getConfigValues();

      expect(config.architectures, ['arm64', 'x64']);
      expect(config.bundle, isTrue);
    });

    test('architectures argument wins over the yaml', () async {
      await File(yamlTestPath)
          .writeAsString('${yamlContent}architectures: [x64]');
      config = Configuration(['--architectures', 'arm64'])
        ..pubspecYamlPath = yamlTestPath
        ..buildFilesFolder = tempFolderPath;
      await config.getConfigValues();

      expect(config.architectures, ['arm64']);
    });

    test('architectures win over architecture', () async {
      final String windowsFolder = p.join(tempFolderPath, 'build', 'windows');
      await Directory(p.join(windowsFolder, 'arm64', 'runner', 'Release'))
          .create(recursive: true);
      config.buildFilesFolder = p.join(windowsFolder, 'runner', 'Release');
      await File(yamlTestPath).writeAsString(
          '${yamlContent}architecture: x64\n  architectures: [arm64, x64]');
      await config.getConfigValues();
      await config.validateConfigValues();

      expect(config.architecture, 'arm64');
    });

    test('architecture alone still works', () async {
      await File(yamlTestPath)
          .writeAsString('${yamlContent}architecture: arm64');
      await config.getConfigValues();

      expect(config.architectures, isEmpty);
      expect(config.msixPath, endsWith('testAppName.msix'));
    });

    test('invalid architectures', () async {
      await File(yamlTestPath)
          .writeAsString('${yamlContent}architectures: [x64, x86]');
      await config.getConfigValues();

      await expectLater(
          config.validateConfigValues,
          throwsA(predicate(
              (String error) => error.contains('Architecture can be'))));
    });

    test('msix path has the architecture in its name', () async {
      await File(yamlTestPath).writeAsString(
          '${yamlContent}architectures: [x64, arm64]\n  output_path: out');
      await config.getConfigValues();

      config.architecture = 'x64';
      expect(config.msixPath, p.join('out', 'testAppName_x64.msix'));
      config.architecture = 'arm64';
      expect(config.msixPath, p.join('out', 'testAppName_arm64.msix'));
      expect(config.msixBundlePath, p.join('out', 'testAppName.msixbundle'));
    });

    test('output goes to build/windows/msix without an output path', () async {
      await File(yamlTestPath)
          .writeAsString('${yamlContent}architectures: [x64, arm64]');
      await config.getConfigValues();
      config.architecture = 'arm64';

      expect(
          config.msixPath,
          p.join(Directory.current.path, 'build', 'windows', 'msix',
              'testAppName_arm64.msix'));
    });

    test('selecting an architecture picks its build folder', () async {
      final String windowsFolder = p.join(tempFolderPath, 'build', 'windows');
      await Directory(p.join(windowsFolder, 'x64', 'runner', 'Release'))
          .create(recursive: true);
      await Directory(p.join(windowsFolder, 'arm64', 'runner', 'Release'))
          .create(recursive: true);
      config.buildFilesFolder = p.join(windowsFolder, 'runner', 'Release');
      await File(yamlTestPath)
          .writeAsString('${yamlContent}architectures: [x64, arm64]');
      await config.getConfigValues();

      await config.selectArchitecture('arm64');
      expect(config.buildFilesFolder,
          p.join(windowsFolder, 'arm64', 'runner', 'Release'));
      await config.selectArchitecture('x64');
      expect(config.buildFilesFolder,
          p.join(windowsFolder, 'x64', 'runner', 'Release'));
    });

    test('a missing build folder is named', () async {
      final String windowsFolder = p.join(tempFolderPath, 'build', 'windows');
      final String arm64Folder =
          p.join(windowsFolder, 'arm64', 'runner', 'Release');
      await Directory(arm64Folder).create(recursive: true);
      await File(p.join(arm64Folder, 'testAppName.exe')).create();
      config.buildFilesFolder = p.join(windowsFolder, 'runner', 'Release');
      await File(yamlTestPath)
          .writeAsString('${yamlContent}architectures: [arm64, x64]');
      await config.getConfigValues();
      await config.validateConfigValues();

      await expectLater(
          config.validateArchitecturesBuildFiles,
          throwsA(predicate((String error) =>
              error.contains(p.join(windowsFolder, 'runner', 'Release')))));
    });
  });

  group('context menu:', () {
    late File fakeContextMenuDll;
    late File fakeContextMenuDll2;
    const String testGuid = 'ba40803c-736a-41f0-ba7c-cdb3eaed7496';
    const String testGuid2 = 'ba40803c-736a-41f0-ba7c-cdb3eaed7497';

    setUp(() async {
      fakeContextMenuDll = await File(p.join(tempFolderPath, 'test.dll'))
          .create(recursive: true);

      fakeContextMenuDll2 = await File(p.join(tempFolderPath, 'test2.dll'))
          .create(recursive: true);
    });

    tearDown(() async {
      if (await fakeContextMenuDll.exists()) {
        await fakeContextMenuDll.delete();
      }

      if (await fakeContextMenuDll2.exists()) {
        await fakeContextMenuDll2.delete();
      }
    });

    test('valid context menu', () async {
      await File(yamlTestPath).writeAsString('''${yamlContent}context_menu:
    dll_path: ${fakeContextMenuDll.path}
    items:
      - type: "*"
        commands:
          - id: command1
            clsid: $testGuid
      - type: .png
        commands:
          - id: command1
            clsid: $testGuid2
            custom_dll: ${fakeContextMenuDll2.path}''');
      await config.getConfigValues();
      await config.validateConfigValues();

      expect(
          config.contextMenuConfiguration?.items.map((e) => e.toString()),
          containsAll([
            ContextMenuItem(type: '*', commands: [
              ContextMenuItemCommand(id: 'command1', clsid: testGuid)
            ]).toString(),
            ContextMenuItem(type: '.png', commands: [
              ContextMenuItemCommand(
                  id: 'command1',
                  clsid: testGuid2,
                  customDllPath: fakeContextMenuDll2.path),
            ]).toString()
          ]));

      expect(
          config.contextMenuConfiguration?.comSurrogateServers
              .map((e) => e.toString()),
          containsAll([
            ContextMenuComSurrogateServer(
              clsid: testGuid,
              dllPath: fakeContextMenuDll.path,
            ).toString(),
            ContextMenuComSurrogateServer(
              clsid: testGuid2,
              dllPath: fakeContextMenuDll2.path,
            ).toString()
          ]));
    });
  });
}
