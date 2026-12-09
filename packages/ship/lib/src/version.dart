/// Versão do kit (igual à tag `vX.Y.Z` do repositório e aos pubspecs).
const kitVersion = '0.3.3';

/// Repositório do kit sugerido pelo `ship init` (docs/10-manter-o-kit.md).
const kitDefaultGit = 'https://github.com/pauloRodri29/flutter-ship-kit.git';

/// `kit.ref` que nunca existiram como tag no repositório do kit (o
/// `doctor` acusa: o `flutter pub get` falha). Ver CHANGELOG 0.2.0.
const kitRefsNeverPublished = {'v0.1.0'};

/// Pacotes do kit que o projeto recebe por git, presos ao `kit.ref`.
const kitPackages = ['ship', 'desktop_updater_flutter', 'desktop_updater'];
