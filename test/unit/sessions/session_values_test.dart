import 'package:glados/glados.dart';
import 'package:remcode/domain/folder.dart';
import 'package:remcode/domain/session_name.dart';

void main() {
  group('ARemcodeSessionNameIsAlsoAValidTmuxName', () {
    for (final ok in ['a', 'api', 'api-work', 'api_work', 'API2', '2026-11-18']) {
      test('"$ok" is a valid name', () => expect(SessionName(ok).isValid, isTrue));
    }

    for (final bad in ['', ' ', 'api.work', 'api:work', 'api work', 'ápi', "api'work", r'api$x', 'a/b']) {
      test('"$bad" is not a valid name', () => expect(SessionName(bad).isValid, isFalse));
    }

    test('surrounding spaces are trimmed before the name is judged', () {
      expect(SessionName('  api  ').text, 'api');
      expect(SessionName('  api  ').isValid, isTrue);
    });

    test('a very long name of valid characters is valid: tmux sets no length limit', () {
      expect(SessionName('a' * 500).isValid, isTrue);
    });

    Glados(any.letterOrDigits).test('letters and digits always make a valid name, unless empty', (text) {
      expect(SessionName(text).isValid, text.isNotEmpty);
    });

    Glados(any.stringOf('abc.:')).test('any name holding . or : is invalid', (text) {
      if (text.contains('.') || text.contains(':')) expect(SessionName(text).isValid, isFalse);
    });
  });

  group('session names compare by their text', () {
    test('two names with the same text are equal', () {
      expect(SessionName('api'), SessionName('api'));
      expect(SessionName('api'), isNot(SessionName('API')));
    });
  });

  group('AFolderStartingWithATildeIsTheHostsHome', () {
    test('~ alone is the home folder', () => expect(Folder('~').shellWord, r'"$HOME"'));
    test('~/x is under the home folder, with the rest quoted', () {
      expect(Folder('~/Code/api').shellWord, r'"$HOME"/'"'Code/api'");
    });
    test('an absolute folder is quoted as it is', () {
      expect(Folder('/srv/api').shellWord, "'/srv/api'");
    });
    test('spaces and quotes in a folder are quoted safely', () {
      expect(Folder("~/My Code/it's").shellWord, r'"$HOME"/'"'My Code/it'\\''s'");
      expect(Folder("/a b/c'd").shellWord, "'/a b/c'\\''d'");
    });
    test('~user is not the owner\'s home and is quoted as it is', () {
      expect(Folder('~other/x').shellWord, "'~other/x'");
    });
    test('the folder expands against a given home for display', () {
      expect(Folder('~/Code/api').expandedFor('/home/owner'), '/home/owner/Code/api');
      expect(Folder('~').expandedFor('/home/owner'), '/home/owner');
      expect(Folder('/srv/api').expandedFor('/home/owner'), '/srv/api');
    });
  });
}
