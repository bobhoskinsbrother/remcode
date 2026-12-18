import 'package:material_ui/material_ui.dart';
import 'package:xterm/xterm.dart';

class Palette {
  const Palette();

  Color get background => const Color(0xFF0D1117);
  Color get surface => const Color(0xFF161B22);
  Color get raised => const Color(0xFF21262D);
  Color get line => const Color(0xFF30363D);
  Color get text => const Color(0xFFE6EDF3);
  Color get muted => const Color(0xFF8B949E);
  Color get accent => const Color(0xFF4EC9B0);
  Color get onAccent => const Color(0xFF04201B);
  Color get warning => const Color(0xFFF0883E);
  Color get danger => const Color(0xFFF85149);
  String get mono => 'monospace';
}

extension type RemcodeTheme._(ThemeData data) implements ThemeData {
  RemcodeTheme.dark() : data = _ThemeBuilding(const Palette()).theme;
}

class _ThemeBuilding {
  const _ThemeBuilding(this.palette);

  final Palette palette;

  ThemeData get theme {
    final scheme = ColorScheme.fromSeed(seedColor: palette.accent, brightness: Brightness.dark).copyWith(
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
        cursor: Color(0xFF4EC9B0),
        selection: Color(0x664EC9B0),
        foreground: Color(0xFFE6EDF3),
        background: Color(0xFF0D1117),
        black: Color(0xFF484F58),
        red: Color(0xFFFF7B72),
        green: Color(0xFF3FB950),
        yellow: Color(0xFFD29922),
        blue: Color(0xFF58A6FF),
        magenta: Color(0xFFBC8CFF),
        cyan: Color(0xFF39C5CF),
        white: Color(0xFFB1BAC4),
        brightBlack: Color(0xFF6E7681),
        brightRed: Color(0xFFFFA198),
        brightGreen: Color(0xFF56D364),
        brightYellow: Color(0xFFE3B341),
        brightBlue: Color(0xFF79C0FF),
        brightMagenta: Color(0xFFD2A8FF),
        brightCyan: Color(0xFF56D4DD),
        brightWhite: Color(0xFFF0F6FC),
        searchHitBackground: Color(0xFFE3B341),
        searchHitBackgroundCurrent: Color(0xFF56D364),
        searchHitForeground: Color(0xFF0D1117),
      );
}
