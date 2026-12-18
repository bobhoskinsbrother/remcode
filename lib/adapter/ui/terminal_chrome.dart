import 'package:material_ui/material_ui.dart';

import '../../domain/title_bar.dart';
import 'theme.dart';

class TerminalChrome extends StatelessWidget {
  const TerminalChrome({super.key, required this.bar, required this.child, this.actions = const []});

  final TitleBar bar;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    const palette = Palette();
    return SafeArea(
      child: Column(
        children: [
          if (bar.isShown)
            Container(
              key: const ValueKey('title-bar'),
              color: palette.background,
              padding: const EdgeInsets.only(left: 16),
              constraints: const BoxConstraints(minHeight: 56),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(bar.sessionName,
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: palette.mono, fontSize: 16, fontWeight: FontWeight.w700, color: palette.text)),
                        Text('${bar.hostName} · ${bar.state.label}',
                            maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: palette.muted)),
                      ],
                    ),
                  ),
                  ...actions,
                ],
              ),
            ),
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(child: child),
                if (bar.showsStateOverTerminal)
                  Positioned(
                    top: 8,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(color: palette.raised, borderRadius: BorderRadius.circular(16)),
                        child: Text(bar.state.label, style: TextStyle(fontFamily: palette.mono, color: palette.warning)),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
