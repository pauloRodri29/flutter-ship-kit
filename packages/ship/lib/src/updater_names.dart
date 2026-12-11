/// Nomes dos arquivos e símbolos do projeto que o `app_update.dart` (gerado)
/// importa e usa, e links para a doc do kit nos arquivos gerados.
///
/// Desde a 0.5.0 o kit gera nomes em inglês (`settings.dart`, `criteria.dart`,
/// `acceptanceCriteria`, `stages`). Projetos criados antes continuam com os
/// nomes em português (`ajustes.dart`, `criterios.dart`, `criteriosDeAceite`,
/// `etapas`), e projetos que renomearam à mão podem ter qualquer combinação:
/// o `ship add updater` lê o que existe e gera o `app_update.dart` com esses
/// nomes, sem quebrar a compilação.
library;

import 'dart:io';

import 'package:path/path.dart' as p;

import 'project.dart';
import 'version.dart';

class UpdaterNames {
  /// Textos, aparelho e armazenamento (`appUpdateTexts`...).
  final String settingsFile;

  /// Critérios de aceite e etapas.
  final String criteriaFile;

  /// A lista de `UpdateCriterion` em [criteriaFile].
  final String criteriaSymbol;

  /// O `UpdateSteps` em [criteriaFile].
  final String stepsSymbol;

  const UpdaterNames({
    required this.settingsFile,
    required this.criteriaFile,
    required this.criteriaSymbol,
    required this.stepsSymbol,
  });

  /// Padrão dos projetos novos (0.5.0+).
  static const english = UpdaterNames(
    settingsFile: 'settings.dart',
    criteriaFile: 'criteria.dart',
    criteriaSymbol: 'acceptanceCriteria',
    stepsSymbol: 'stages',
  );

  /// Gerados até a 0.4.0.
  static const legacy = UpdaterNames(
    settingsFile: 'ajustes.dart',
    criteriaFile: 'criterios.dart',
    criteriaSymbol: 'criteriosDeAceite',
    stepsSymbol: 'etapas',
  );

  /// Algum nome ainda é o antigo, em português.
  bool get usesLegacy =>
      settingsFile == legacy.settingsFile ||
      criteriaFile == legacy.criteriaFile ||
      criteriaSymbol == legacy.criteriaSymbol ||
      stepsSymbol == legacy.stepsSymbol;

  /// Lê os nomes do projeto em [dir] (a pasta `updater.dir`, absoluta).
  /// Arquivo: o em inglês se existir, senão o antigo, senão o em inglês
  /// (projeto novo). Símbolos: os declarados no arquivo de critérios; sem
  /// declaração reconhecível, o padrão do nome do arquivo.
  static UpdaterNames detect(String dir) {
    String pick(String english, String legacy) =>
        File(p.join(dir, english)).existsSync()
            ? english
            : File(p.join(dir, legacy)).existsSync()
                ? legacy
                : english;
    final settings = pick(
        UpdaterNames.english.settingsFile, UpdaterNames.legacy.settingsFile);
    final criteria = pick(
        UpdaterNames.english.criteriaFile, UpdaterNames.legacy.criteriaFile);
    final base = criteria == UpdaterNames.legacy.criteriaFile
        ? legacy
        : UpdaterNames.english;
    final file = File(p.join(dir, criteria));
    final text = file.existsSync() ? file.readAsStringSync() : '';
    return UpdaterNames(
      settingsFile: settings,
      criteriaFile: criteria,
      criteriaSymbol: criteriaSymbolIn(text) ?? base.criteriaSymbol,
      stepsSymbol: stepsSymbolIn(text) ?? base.stepsSymbol,
    );
  }

  /// Valores `@@...@@` dos modelos do updater.
  Map<String, String> get values => {
        'settings_file': settingsFile,
        'criteria_file': criteriaFile,
        'criteria_symbol': criteriaSymbol,
        'steps_symbol': stepsSymbol,
        // Em ordem alfabética (lint directives_ordering), com qualquer nome.
        'local_imports': ([settingsFile, criteriaFile, 'update_ui.dart']
              ..sort())
            .map((f) => "import '$f';")
            .join('\n'),
      };
}

// Só declarações no nível de cima (sem recuo), para não pegar exemplos.
final _criteriaDecl = RegExp(
    r'^(?:final|const)\s+(?:List<UpdateCriterion>\s+(\w+)\s*=|(\w+)\s*=\s*'
    r'(?:const\s+)?<UpdateCriterion>\s*\[)',
    multiLine: true);
final _stepsDecl = RegExp(
    r'^(?:final|const)\s+(?:UpdateSteps\s+(\w+)\s*=|(\w+)\s*=\s*'
    r'(?:const\s+)?UpdateSteps\s*\()',
    multiLine: true);

/// Nome da lista de critérios declarada em [text], ou `null`.
String? criteriaSymbolIn(String text) {
  final m = _criteriaDecl.firstMatch(text);
  return m == null ? null : m[1] ?? m[2];
}

/// Nome do `UpdateSteps` declarado em [text], ou `null`.
String? stepsSymbolIn(String text) {
  final m = _stepsDecl.firstMatch(text);
  return m == null ? null : m[1] ?? m[2];
}

/// Início da linha `];` que fecha a lista de critérios em [text], ou `null`.
/// O `ship add criterion` insere ali quando não acha a marca.
int? criteriaListEnd(String text) {
  final m = _criteriaDecl.firstMatch(text);
  if (m == null) return null;
  final end =
      RegExp(r'^\];', multiLine: true).firstMatch(text.substring(m.end));
  return end == null ? null : m.end + end.start;
}

/// Pasta `docs` do kit no GitHub, na tag [kitRef]: os arquivos gerados
/// apontam para a doc da versão que os gerou. Sem um [kitGit] do GitHub,
/// usa o repositório padrão do kit.
String kitDocsUrl(String kitGit, String kitRef) {
  var (owner, name) = parseGitHubRemote(kitGit);
  if (owner == null) (owner, name) = parseGitHubRemote(kitDefaultGit);
  return 'https://github.com/$owner/$name/blob/$kitRef/docs';
}
