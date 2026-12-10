/// CLI do flutter-ship-kit. Uso: `dart run ship:ship --help`.
library;

export 'src/config.dart';
export 'src/mobile_build.dart';
export 'src/patches.dart';
export 'src/project.dart'
    show
        LockedPackage,
        ProjectInfo,
        ProjectException,
        lockedPackage,
        parseGitHubRemote;
export 'src/release.dart';
export 'src/runner.dart';
export 'src/version.dart';
export 'src/writer.dart';
