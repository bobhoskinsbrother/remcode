import 'package:material_ui/material_ui.dart';

import '../../domain/strip_keys.dart';
import '../../domain/strip_layout.dart';
import 'theme.dart';

class KeyStrip extends StatelessWidget {
  const KeyStrip({super.key, required this.keys, required this.ctrlHeld, required this.onKey});

  final Iterable<StripKey> keys;
  final bool ctrlHeld;
  final void Function(StripKey key) onKey;

  @override
  Widget build(BuildContext context) {
    const palette = Palette();
    return Material(
      color: palette.surface,
      child: LayoutBuilder(builder: (context, constraints) {
        final layout = StripLayout(screenWidthInDp: constraints.maxWidth, keyCount: keys.length);
        final row = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final key in keys)
              _StripButton(
                stripKey: key,
                width: layout.keyWidthInDp,
                height: layout.keyHeightInDp,
                held: key.isModifier && ctrlHeld,
                onTap: () => onKey(key),
              ),
          ],
        );
        return SizedBox(
          height: layout.keyHeightInDp,
          child: layout.scrolls ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: row) : row,
        );
      }),
    );
  }
}

class _StripButton extends StatelessWidget {
  const _StripButton({required this.stripKey, required this.width, required this.height, required this.held, required this.onTap});

  final StripKey stripKey;
  final double width;
  final double height;
  final bool held;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const palette = Palette();
    return Semantics(
      key: ValueKey('strip-${stripKey.label}'),
      button: true,
      toggled: stripKey.isModifier ? held : null,
      label: stripKey.spokenLabel,
      onTap: onTap,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        height: height,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 5),
          child: Material(
            color: held ? palette.accent : palette.raised,
            borderRadius: BorderRadius.circular(8),
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              splashColor: palette.accent.withValues(alpha: 0.35),
              highlightColor: palette.accent.withValues(alpha: 0.18),
              onTap: onTap,
              child: Center(
                child: Text(
                  stripKey.label,
                  style: TextStyle(
                    fontFamily: palette.mono,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: held ? palette.onAccent : palette.text,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
