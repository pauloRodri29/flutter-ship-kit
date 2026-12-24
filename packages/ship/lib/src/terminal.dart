import 'dart:io';

/// Terminal de verdade, onde dá para ler o Enter e esconder o que é
/// digitado. No Windows, entrada vinda de NUL diz `hasTerminal` = true, mas
/// ler o modo de linha falha.
bool isInteractive() {
  if (!stdin.hasTerminal) return false;
  try {
    stdin.lineMode;
    return true;
  } on StdinException {
    return false;
  }
}

/// Área de transferência do sistema. Texto vazio limpa.
Future<bool> copyToClipboard(String text) async {
  final candidates = Platform.isWindows
      ? [
          ['clip']
        ]
      : Platform.isMacOS
          ? [
              ['pbcopy']
            ]
          : [
              ['wl-copy'],
              ['xclip', '-selection', 'clipboard'],
              ['xsel', '--clipboard', '--input'],
            ];
  for (final cmd in candidates) {
    try {
      final proc = await Process.start(cmd.first, cmd.sublist(1),
          runInShell: Platform.isWindows);
      proc.stdin.write(text);
      await proc.stdin.close();
      if (await proc.exitCode == 0) return true;
    } on ProcessException {
      continue;
    }
  }
  return false;
}

/// Espera o Enter (ou o fim da entrada).
void waitEnter(String prompt) {
  stdout.write(prompt);
  try {
    stdin.readLineSync();
  } on StdinException {
    stdout.writeln();
  }
}

/// Lê uma linha sem mostrar o que é digitado.
String? readHidden(String prompt) {
  stdout.write(prompt);
  final echo = stdin.echoMode;
  try {
    stdin.echoMode = false;
    return stdin.readLineSync();
  } finally {
    stdin.echoMode = echo;
    stdout.writeln();
  }
}
