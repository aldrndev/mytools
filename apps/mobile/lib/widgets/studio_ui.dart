import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// Formats raw numeric input with Indonesian dot thousand separators (e.g. 15.000.000).
class ThousandSeparatorFormatter extends TextInputFormatter {
  const ThousandSeparatorFormatter();

  static String formatDigits(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return '';
    final stripped = digits.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    final buffer = StringBuffer();
    for (var i = 0; i < stripped.length; i++) {
      final reverseIndex = stripped.length - i;
      buffer.write(stripped[i]);
      if (reverseIndex > 1 && reverseIndex % 3 == 1) {
        buffer.write('.');
      }
    }
    return buffer.toString();
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (newValue.text.isEmpty) {
      return const TextEditingValue();
    }
    final formatted = formatDigits(newValue.text);
    if (formatted.isEmpty) {
      return const TextEditingValue();
    }

    // Count how many digits were before the cursor in newValue
    final cursorOffset = newValue.selection.end.clamp(0, newValue.text.length);
    var digitsBeforeCursor = 0;
    for (var i = 0; i < cursorOffset; i++) {
      final code = newValue.text.codeUnitAt(i);
      if (code >= 48 && code <= 57) {
        digitsBeforeCursor++;
      }
    }

    var newCursor = 0;
    var seenDigits = 0;
    while (newCursor < formatted.length && seenDigits < digitsBeforeCursor) {
      final code = formatted.codeUnitAt(newCursor);
      if (code >= 48 && code <= 57) {
        seenDigits++;
      }
      newCursor++;
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: newCursor),
    );
  }
}

class StudioAmbientCanvas extends StatelessWidget {
  const StudioAmbientCanvas({
    super.key,
    required this.accentColor,
    required this.child,
  });

  final Color accentColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1E2848), AppColors.bgPrimary, Color(0xFF131A31)],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(0.9, -0.60),
                    radius: 0.81,
                    colors: [
                      accentColor.withValues(alpha: 0.27),
                      accentColor.withValues(alpha: 0.07),
                      Colors.transparent,
                    ],
                    stops: const [0, 0.52, 1],
                  ),
                ),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

/// Bounded blur for navigation, toolbars, and sheets.
class StudioGlass extends StatelessWidget {
  const StudioGlass({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.radius = const BorderRadius.all(Radius.circular(28)),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x52050917),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          enabled: !highContrast,
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radius,
              color: highContrast ? AppColors.glassInk : null,
              gradient: highContrast
                  ? null
                  : const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppColors.glassLight, AppColors.glassDark],
                    ),
              border: Border.all(
                color: highContrast
                    ? AppColors.borderSpecular
                    : AppColors.borderStrong,
              ),
            ),
            child: Material(
              color: Colors.transparent,
              child: Padding(padding: padding, child: child),
            ),
          ),
        ),
      ),
    );
  }
}

class StudioScreenHeader extends StatelessWidget {
  const StudioScreenHeader({
    super.key,
    required this.title,
    this.actions = const [],
  });

  final String title;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(title, style: AppTextStyles.screenTitle),
              ),
            ),
            if (actions.isNotEmpty) ...[const SizedBox(width: 12), ...actions],
          ],
        ),
      ),
    );
  }
}

/// Layered tonal surface card with hairline border and optional subtle top highlight.
class StudioSurfaceCard extends StatelessWidget {
  const StudioSurfaceCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.borderColor,
    this.gradientColors,
    this.radius = 24,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? borderColor;
  final List<Color>? gradientColors;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    final content = Container(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors:
              gradientColors ?? const [Color(0xE52C3B62), Color(0xF01A2340)],
        ),
        border: Border.all(color: borderColor ?? AppColors.borderSubtle),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33060918),
            blurRadius: 20,
            offset: Offset(0, 7),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );

    if (onTap == null) return content;

    return Material(
      color: Colors.transparent,
      child: InkWell(borderRadius: borderRadius, onTap: onTap, child: content),
    );
  }
}

/// Compact pill for secondary actions with a 48 dp minimum tap target.
class StudioActionPill extends StatelessWidget {
  const StudioActionPill({
    super.key,
    required this.icon,
    this.label,
    required this.onTap,
    this.tooltip,
    this.active = false,
    this.accentColor = AppColors.skyPrimary,
  });

  final IconData icon;
  final String? label;
  final VoidCallback? onTap;
  final String? tooltip;
  final bool active;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final button = Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: enabled
            ? () {
                HapticFeedback.selectionClick();
                onTap!();
              }
            : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: label != null ? 12 : 10,
              vertical: 9,
            ),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  accentColor.withValues(alpha: active ? 0.25 : 0.12),
                  accentColor.withValues(alpha: active ? 0.10 : 0.03),
                ],
              ),
              borderRadius: BorderRadius.circular(99),
              border: Border.all(
                color: active
                    ? accentColor.withValues(alpha: 0.45)
                    : AppColors.borderStrong,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 17,
                  color: !enabled
                      ? AppColors.textMuted
                      : active
                      ? accentColor
                      : AppColors.textPrimary,
                ),
                if (label != null) ...[
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label!,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: !enabled
                            ? AppColors.textMuted
                            : active
                            ? accentColor
                            : AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: button);
    }
    return button;
  }
}

/// Primary gradient/specular CTA button with haptic feedback and >=48pt hit area.
class StudioPrimaryButton extends StatelessWidget {
  const StudioPrimaryButton({
    super.key,
    required this.label,
    this.icon,
    required this.onPressed,
    this.color = AppColors.skyPrimary,
    this.deepColor = AppColors.skyDeep,
    this.compact = false,
  });

  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final Color color;
  final Color deepColor;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final radius = BorderRadius.circular(99);
    final foreground = enabled ? AppColors.bgPrimary : AppColors.textPrimary;

    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: enabled
              ? () {
                  HapticFeedback.lightImpact();
                  onPressed!();
                }
              : null,
          child: Container(
            constraints: BoxConstraints(minHeight: compact ? 48 : 50),
            padding: EdgeInsets.symmetric(
              horizontal: compact ? 16 : 20,
              vertical: compact ? 11 : 13,
            ),
            decoration: BoxDecoration(
              borderRadius: radius,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: enabled
                    ? [
                        Color.lerp(color, Colors.white, 0.47) ?? color,
                        deepColor,
                      ]
                    : [AppColors.bgElevated, AppColors.bgElevated],
              ),
              border: Border.all(
                color: enabled
                    ? AppColors.borderSpecular
                    : AppColors.borderSubtle,
              ),
              boxShadow: enabled
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.24),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 18, color: foreground),
                  const SizedBox(width: 8),
                ],
                Flexible(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Stacked-label precision text field (avoids stock Material floating-cutout outline clutter).
class StudioField extends StatelessWidget {
  const StudioField({
    super.key,
    required this.label,
    required this.controller,
    this.errorText,
    this.hint,
    this.maxLines = 1,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.accentColor = AppColors.emeraldPrimary,
    this.onChanged,
  });

  final String label;
  final TextEditingController controller;
  final String? errorText;
  final String? hint;
  final int maxLines;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final Color accentColor;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          onChanged: onChanged,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: AppColors.textPrimary,
          ),
          decoration: InputDecoration(
            errorText: errorText,
            errorMaxLines: 2,
            hintText: hint,
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: accentColor, width: 1.4),
            ),
          ),
        ),
      ],
    );
  }
}

/// Precision Rupiah input field with tabular digits, live dot-thousand formatting, and Rp badge.
class StudioCurrencyField extends StatelessWidget {
  const StudioCurrencyField({
    super.key,
    required this.label,
    required this.controller,
    this.errorText,
    required this.onChanged,
    this.emphasized = false,
  });

  final String label;
  final TextEditingController controller;
  final String? errorText;
  final ValueChanged<String> onChanged;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: emphasized ? FontWeight.w700 : FontWeight.w600,
            color: emphasized
                ? AppColors.emeraldBright
                : AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          inputFormatters: const [ThousandSeparatorFormatter()],
          onChanged: onChanged,
          style: TextStyle(
            fontSize: emphasized ? 16 : 14,
            fontWeight: emphasized ? FontWeight.w700 : FontWeight.w600,
            color: AppColors.textPrimary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
          decoration: InputDecoration(
            errorText: errorText,
            errorMaxLines: 2,
            hintText: '0',
            fillColor: emphasized
                ? AppColors.emeraldPrimary.withValues(alpha: 0.07)
                : AppColors.bgElevated,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: emphasized
                    ? AppColors.emeraldPrimary.withValues(alpha: 0.35)
                    : AppColors.borderSubtle,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(
                color: AppColors.emeraldBright,
                width: 1.5,
              ),
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 42,
              minHeight: 0,
            ),
            prefixIcon: const Padding(
              padding: EdgeInsets.only(left: 12, right: 6),
              child: Text(
                'Rp',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textMuted,
                ),
              ),
            ),
            suffixIcon: controller.text.isNotEmpty
                ? IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Kosongkan',
                    onPressed: () {
                      controller.clear();
                      onChanged('');
                    },
                    icon: const Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: AppColors.textMuted,
                    ),
                  )
                : null,
          ),
        ),
      ],
    );
  }
}

/// Tactile selector row that opens a structured modal bottom sheet instead of cramped dropdowns.
class StudioSelectorField extends StatelessWidget {
  const StudioSelectorField({
    super.key,
    required this.label,
    required this.valueText,
    this.badgeText,
    required this.onTap,
  });

  final String label;
  final String valueText;
  final String? badgeText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 6),
        Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              HapticFeedback.selectionClick();
              onTap();
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
              decoration: BoxDecoration(
                color: AppColors.bgElevated,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Row(
                children: [
                  if (badgeText != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.emeraldPrimary.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: AppColors.emeraldPrimary.withValues(
                            alpha: 0.35,
                          ),
                        ),
                      ),
                      child: Text(
                        badgeText!,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.emeraldBright,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: Text(
                      valueText,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Consistent bottom-sheet container with drag pill handle and keyboard-inset safety.
class StudioSheetBody extends StatelessWidget {
  const StudioSheetBody({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 24),
  });

  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.viewInsetsOf(context).bottom;
    return StudioGlass(
      radius: const BorderRadius.vertical(top: Radius.circular(32)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            padding.left,
            padding.top,
            padding.right,
            padding.bottom + inset,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppColors.textMuted,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Flexible(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

class StudioBottomDockItem {
  const StudioBottomDockItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.accentColor,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final Color accentColor;
}

class StudioBottomDock extends StatelessWidget {
  const StudioBottomDock({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
    required this.items,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;
  final List<StudioBottomDockItem> items;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 5, 14, 10),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: StudioGlass(
            radius: const BorderRadius.all(Radius.circular(36)),
            padding: const EdgeInsets.all(5),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, item) in items.indexed)
                    Expanded(
                      child: Semantics(
                        selected: index == selectedIndex,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(31),
                          onTap: () {
                            if (index != selectedIndex) {
                              HapticFeedback.selectionClick();
                              onSelected(index);
                            }
                          },
                          child: AnimatedContainer(
                            duration: reduceMotion
                                ? Duration.zero
                                : const Duration(milliseconds: 180),
                            constraints: const BoxConstraints(minHeight: 57),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(31),
                              color: index == selectedIndex
                                  ? item.accentColor.withValues(alpha: 0.16)
                                  : Colors.transparent,
                              border: Border.all(
                                color: index == selectedIndex
                                    ? item.accentColor.withValues(alpha: 0.36)
                                    : Colors.transparent,
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  index == selectedIndex
                                      ? item.activeIcon
                                      : item.icon,
                                  size: 21,
                                  color: index == selectedIndex
                                      ? item.accentColor
                                      : AppColors.textSecondary,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.label,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: index == selectedIndex
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: index == selectedIndex
                                        ? AppColors.textPrimary
                                        : AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class StudioDocumentArtwork extends StatelessWidget {
  const StudioDocumentArtwork({super.key});

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: 216,
        height: 176,
        child: Stack(
          alignment: Alignment.center,
          children: [
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    radius: 0.53,
                    colors: [
                      Color(0xA86D80DF),
                      Color(0x3D6D80DF),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              top: 20,
              right: 42,
              child: Transform.rotate(
                angle: math.pi / 8,
                child: const _ArtworkPage(front: false),
              ),
            ),
            Positioned(
              top: 26,
              left: 42,
              child: Transform.rotate(
                angle: -math.pi / 14,
                child: const _ArtworkPage(front: true),
              ),
            ),
            const Positioned(
              right: 23,
              bottom: 22,
              child: StudioGlass(
                radius: BorderRadius.all(Radius.circular(26)),
                child: SizedBox(
                  width: 52,
                  height: 52,
                  child: Icon(Icons.edit_outlined, color: AppColors.skyBright),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArtworkPage extends StatelessWidget {
  const _ArtworkPage({required this.front});

  final bool front;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 96,
      height: 124,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xA4D9EAFF)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: front
              ? const [Color(0xB1BBE5FF), Color(0x847F93DF), Color(0xA6C2CFFF)]
              : const [Color(0xAAAFB6FF), Color(0x627C88CB)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x730B153B),
            blurRadius: 16,
            offset: Offset(0, 9),
          ),
        ],
      ),
      child: front
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.description_outlined,
                  size: 29,
                  color: Colors.white,
                ),
                const SizedBox(height: 12),
                for (final width in [56.0, 44.0, 28.0])
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    width: width,
                    height: 3,
                    decoration: BoxDecoration(
                      color: const Color(0xC5E5F1FF),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            )
          : null,
    );
  }
}
