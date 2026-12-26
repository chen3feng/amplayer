import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/output_devices.dart';
import '../skin.dart';
import '../state/player_controller.dart';
import 'skin_icons.dart';
import 'skin_widgets.dart';

/// Skinned dialog listing the system default plus every available playback
/// device. The device list is refreshed whenever the dialog opens.
Future<void> showOutputDeviceDialog(BuildContext context, PlayerController c) {
  return showDialog<void>(
    context: context,
    barrierColor: const Color(0xAA000000),
    builder: (ctx) => _OutputDeviceDialog(c: c),
  );
}

class _OutputDeviceDialog extends StatefulWidget {
  const _OutputDeviceDialog({required this.c});

  final PlayerController c;

  @override
  State<_OutputDeviceDialog> createState() => _OutputDeviceDialogState();
}

class _OutputDeviceDialogState extends State<_OutputDeviceDialog> {
  @override
  void initState() {
    super.initState();
    // Refresh once the dialog is mounted so notifications do not fire during
    // the initial build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.c.refreshOutputDevices();
    });
  }

  void _select(BuildContext ctx, OutputDeviceInfo? device) {
    final ok = widget.c.selectOutputDevice(device);
    if (ok && ctx.mounted) Navigator.of(ctx).pop();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.c,
      builder: (ctx, _) {
        final m = widget.c.outputDevices;
        final preferred = m.preferredName;
        final defaultDev = m.systemDefaultDevice;
        final notice = m.notice;
        final onlyDefault = defaultTargetPlatform == TargetPlatform.android;
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440, maxHeight: 520),
            child: WinampWindow(
              title: 'OUTPUT DEVICE',
              leading: [
                Padding(
                  padding: const EdgeInsets.only(right: 2),
                  child: SkinButton(
                    width: 26,
                    height: 26,
                    child: const SkinIcon(SkinIconType.window, size: 14),
                  ),
                ),
              ],
              trailing: [
                titleButton(
                  SkinIconType.close,
                  () => Navigator.of(ctx).pop(),
                  tooltip: 'Close',
                ),
              ],
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Container(
                        constraints: const BoxConstraints(maxHeight: 320),
                        decoration: insetDecoration(color: Skin.insetFill),
                        clipBehavior: Clip.antiAlias,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          child: Column(
                            children: [
                              _DeviceRow(
                                label: 'System default',
                                sublabel: defaultDev?.name,
                                selected: preferred == null,
                                onTap: () => _select(ctx, null),
                              ),
                              Divider(
                                height: 9,
                                thickness: 1,
                                color: Skin.insetBorder,
                              ),
                              for (final d in m.devices)
                                _DeviceRow(
                                  label: d.name,
                                  sublabel: d.isDefault
                                      ? 'System default device'
                                      : null,
                                  selected:
                                      preferred != null && d.name == preferred,
                                  onTap: () => _select(ctx, d),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (notice != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.warning_amber_rounded,
                              size: 16,
                              color: m.error != null ? Skin.red : Skin.orange,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                notice,
                                style: TextStyle(
                                  fontFamily: 'BarlowSemiCondensed',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: m.error != null
                                      ? Skin.red
                                      : Skin.orange,
                                  height: 1.25,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Text(
                          onlyDefault
                              ? 'Android uses the system audio route.'
                              : 'Output: ${m.activeLabel}',
                          style: TextStyle(
                            fontFamily: 'BarlowSemiCondensed',
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: Skin.textDim,
                          ),
                        ),
                      ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SkinButton(
                          width: 92,
                          height: 30,
                          onTap: () => widget.c.refreshOutputDevices(),
                          child: Text('Refresh', style: SkinText.button(14)),
                        ),
                        const SizedBox(width: 8),
                        SkinButton(
                          width: 80,
                          height: 30,
                          onTap: () => Navigator.of(ctx).pop(),
                          child: Text('Close', style: SkinText.button(14)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DeviceRow extends StatelessWidget {
  const _DeviceRow({
    required this.label,
    required this.selected,
    required this.onTap,
    this.sublabel,
  });

  final String label;
  final String? sublabel;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(2),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              child: selected
                  ? Text(
                      '•',
                      style: TextStyle(
                        color: Skin.gold,
                        fontSize: 18,
                        height: 1.0,
                      ),
                    )
                  : null,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'BarlowSemiCondensed',
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Skin.textLight,
                    ),
                  ),
                  if (sublabel != null)
                    Text(
                      sublabel!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'BarlowSemiCondensed',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Skin.textDim,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
