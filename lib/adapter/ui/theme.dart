import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

class Palette {
  const Palette();

  Color get background => const Color(0xFFF7FAF9);
  Color get surface => const Color(0xFFFFFFFF);
  Color get raised => const Color(0xFFE2ECEA);
  Color get line => const Color(0xFFB8C8C5);
  Color get text => const Color(0xFF182B2A);
  Color get muted => const Color(0xFF506564);
  Color get accent => const Color(0xFF006B60);
  Color get onAccent => const Color(0xFFFFFFFF);
  Color get warning => const Color(0xFF894600);
  Color get danger => const Color(0xFFB3261E);
  String get mono => 'monospace';
}

extension type RemcodeTheme._(ThemeData data) implements ThemeData {
  RemcodeTheme.light() : data = _ThemeBuilding(const Palette()).theme;
}

class _ThemeBuilding {
  const _ThemeBuilding(this.palette);

  final Palette palette;

  ThemeData get theme {
    final scheme = ColorScheme.fromSeed(seedColor: palette.accent, brightness: Brightness.light).copyWith(
      primary: palette.accent,
      onPrimary: palette.onAccent,
      surface: palette.surface,
      onSurface: palette.text,
      error: palette.danger,
    );
    final base = ThemeData(colorScheme: scheme, useMaterial3: true, scaffoldBackgroundColor: palette.background);
    return base.copyWith(
      textTheme: base.textTheme.apply(bodyColor: palette.text, displayColor: palette.text),
      appBarTheme: AppBarTheme(
        backgroundColor: palette.background,
        foregroundColor: palette.text,
        elevation: 0,
        titleTextStyle: base.textTheme.titleLarge?.copyWith(color: palette.text),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: palette.surface,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: palette.line)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: palette.line)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: palette.accent)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: palette.accent,
        foregroundColor: palette.onAccent,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
      ),
      bottomSheetTheme: BottomSheetThemeData(backgroundColor: palette.surface, showDragHandle: true),
      dividerColor: palette.line,
    );
  }
}

class TerminalColours {
  const TerminalColours();

  TerminalTheme get theme => const TerminalTheme(
        cursor: Color(0xFF006B60),
        selection: Color(0x553BC5AE),
        foreground: Color(0xFF182B2A),
        background: Color(0xFFFBFDFC),
        black: Color(0xFF000000),
        red: Color(0xFFAC2528),
        green: Color(0xFF00864C),
        yellow: Color(0xFF805400),
        blue: Color(0xFF2356A5),
        magenta: Color(0xFF7C3698),
        cyan: Color(0xFF00686B),
        white: Color(0xFF495C61),
        brightBlack: Color(0xFF59696D),
        brightRed: Color(0xFFC42837),
        brightGreen: Color(0xFF007342),
        brightYellow: Color(0xFF974700),
        brightBlue: Color(0xFF115FD0),
        brightMagenta: Color(0xFFA42B83),
        brightCyan: Color(0xFF006F83),
        brightWhite: Color(0xFF263B42),
        searchHitBackground: Color(0xFFFFE598),
        searchHitBackgroundCurrent: Color(0xFF8DEBD2),
        searchHitForeground: Color(0xFF182B2A),
      );
}
