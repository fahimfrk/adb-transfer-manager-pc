import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import 'home.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    await windowManager.ensureInitialized();

    const windowOptions = WindowOptions(
      size: Size(1100, 720),
      minimumSize: Size(800, 520),
      center: true,
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility: false,
    );

    await windowManager.waitUntilReadyToShow(windowOptions, () async {
      await windowManager.show();
      await windowManager.focus();
    });
  }

  runApp(const AdbTransferApp());
}

class AdbTransferApp extends StatelessWidget {
  const AdbTransferApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ADB File Transfer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.blue, useMaterial3: true),
      darkTheme: ThemeData(
        colorSchemeSeed: Colors.blue,
        brightness: Brightness.dark,
        useMaterial3: true,
      ),
      themeMode: ThemeMode.system,
      home: const ZenCompactWindowFrame(child: FileManagerScreen()),
    );
  }
}

/// Zen Browser-style compact auto-hiding top toolbar with integrated window controls.
class ZenCompactWindowFrame extends StatefulWidget {
  final Widget child;

  const ZenCompactWindowFrame({super.key, required this.child});

  @override
  State<ZenCompactWindowFrame> createState() => _ZenCompactWindowFrameState();
}

class _ZenCompactWindowFrameState extends State<ZenCompactWindowFrame> {
  static const double _barHeight = 36.0;
  static const double _triggerHeight = 6.0;

  bool _isToolbarVisible = false;
  bool _isMaximized = false;
  Timer? _hideTimer;

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _onHoverEnter() {
    _hideTimer?.cancel();
    if (!_isToolbarVisible) {
      setState(() => _isToolbarVisible = true);
    }
  }

  void _onHoverExit() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(milliseconds: 280), () {
      if (mounted) {
        setState(() => _isToolbarVisible = false);
      }
    });
  }

  Future<void> _toggleMaximize() async {
    final maximized = await windowManager.isMaximized();
    if (maximized) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
    final updated = await windowManager.isMaximized();
    if (mounted) {
      setState(() => _isMaximized = updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop =
        Platform.isWindows || Platform.isLinux || Platform.isMacOS;
    if (!isDesktop) return widget.child;

    final colorScheme = Theme.of(context).colorScheme;

    return Stack(
      children: [
        // Main app content occupies 100% of the window
        widget.child,

        // Thin top-edge hotzone to trigger the sliding toolbar
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: _triggerHeight,
          child: MouseRegion(opaque: false, onEnter: (_) => _onHoverEnter()),
        ),

        // Zen-style sliding overlay top bar
        AnimatedPositioned(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          top: _isToolbarVisible ? 0 : -_barHeight,
          left: 0,
          right: 0,
          height: _barHeight,
          child: MouseRegion(
            onEnter: (_) => _onHoverEnter(),
            onExit: (_) => _onHoverExit(),
            child: Material(
              elevation: 4,
              color: colorScheme.surfaceContainerHigh.withValues(alpha: 0.96),
              child: Container(
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.4),
                    ),
                  ),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    // Drag region spanning the toolbar
                    Expanded(
                      child: GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onPanStart: (_) => windowManager.startDragging(),
                        onDoubleTap: _toggleMaximize,
                        child: Row(
                          children: [
                            Icon(
                              Icons.drag_indicator,
                              size: 15,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'ADB File Transfer',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    // Window control buttons (Minimize / Maximize / Close)
                    _ZenWindowButton(
                      tooltip: 'Minimize',
                      icon: Icons.remove_rounded,
                      onPressed: () => windowManager.minimize(),
                    ),
                    const SizedBox(width: 4),
                    _ZenWindowButton(
                      tooltip: _isMaximized ? 'Restore' : 'Maximize',
                      icon: _isMaximized
                          ? Icons.filter_none_rounded
                          : Icons.crop_square_rounded,
                      iconSize: 13,
                      onPressed: _toggleMaximize,
                    ),
                    const SizedBox(width: 4),
                    _ZenWindowButton(
                      tooltip: 'Close',
                      icon: Icons.close_rounded,
                      isClose: true,
                      onPressed: () => windowManager.close(),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ZenWindowButton extends StatefulWidget {
  final String tooltip;
  final IconData icon;
  final double iconSize;
  final bool isClose;
  final VoidCallback onPressed;

  const _ZenWindowButton({
    required this.tooltip,
    required this.icon,
    this.iconSize = 15,
    this.isClose = false,
    required this.onPressed,
  });

  @override
  State<_ZenWindowButton> createState() => _ZenWindowButtonState();
}

class _ZenWindowButtonState extends State<_ZenWindowButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final bgColor = _hovered
        ? (widget.isClose
              ? Colors.red.shade600
              : colorScheme.onSurface.withValues(alpha: 0.1))
        : Colors.transparent;

    final fgColor = _hovered && widget.isClose
        ? Colors.white
        : colorScheme.onSurface;

    return Tooltip(
      message: widget.tooltip,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 28,
            height: 24,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Icon(widget.icon, size: widget.iconSize, color: fgColor),
          ),
        ),
      ),
    );
  }
}
