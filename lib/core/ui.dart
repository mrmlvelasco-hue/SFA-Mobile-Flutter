import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'app_theme.dart';

/// Building blocks of the "SFA Mobile & Portal — UI/UX Mockups" design, shared by the screens.

enum Tone { success, warning, info, neutral, danger }

extension ToneColors on Tone {
  Color get background => switch (this) {
        Tone.success => AppColors.successBg,
        Tone.warning => AppColors.warningBg,
        Tone.info => AppColors.infoBg,
        Tone.neutral => AppColors.neutralBg,
        Tone.danger => AppColors.dangerBg,
      };

  Color get foreground => switch (this) {
        Tone.success => AppColors.successFg,
        Tone.warning => AppColors.warningFg,
        Tone.info => AppColors.infoFg,
        Tone.neutral => AppColors.neutralFg,
        Tone.danger => AppColors.danger,
      };
}

/// A small rounded status label ("Ordered", "In call", "Works offline", ...).
class StatusPill extends StatelessWidget {
  const StatusPill(this.text, {super.key, this.tone = Tone.neutral});
  final String text;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(color: tone.background, borderRadius: BorderRadius.circular(8)),
      child: Text(text,
          maxLines: 1,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: tone.foreground)),
    );
  }
}

/// A white card with the mockups' 1px border and 14px corners.
class SfaCard extends StatelessWidget {
  const SfaCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.onTap, this.color});
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
      side: const BorderSide(color: AppColors.border),
    );
    return Material(
      color: color ?? AppColors.surface,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? Padding(padding: padding, child: child) : InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

/// The square tinted badge with a sequence number or a two-letter tag ("08", "SO").
class TagBadge extends StatelessWidget {
  const TagBadge(this.text, {super.key, this.size = 36});
  final String text;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: AppColors.tint, borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: AppText.display(size > 36 ? 15 : 13, color: AppColors.primary)),
    );
  }
}

/// A thin rounded progress bar.
class SlimProgress extends StatelessWidget {
  const SlimProgress({super.key, required this.value, this.height = 6, this.color = AppColors.primary, this.track = AppColors.track});
  final double value;
  final double height;
  final Color color;
  final Color track;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(height / 2),
      child: LinearProgressIndicator(
        value: value.clamp(0.0, 1.0),
        minHeight: height,
        color: color,
        backgroundColor: track,
      ),
    );
  }
}

/// The navy header used on Home and the call screen; draws under the status bar.
class NavyHeader extends StatelessWidget {
  const NavyHeader({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(20, 12, 20, 18)});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Container(
        width: double.infinity,
        color: AppColors.navy,
        padding: padding.copyWith(top: padding.top + MediaQuery.of(context).padding.top),
        child: child,
      ),
    );
  }
}

/// The white page header of the list screens: big title, optional subtitle, trailing action,
/// and anything below (search field, filter chips).
class PageHeader extends StatelessWidget {
  const PageHeader({super.key, required this.title, this.subtitle, this.trailing, this.bottom, this.onBack});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget? bottom;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          color: AppColors.surface,
          border: Border(bottom: BorderSide(color: AppColors.border)),
        ),
        padding: EdgeInsets.fromLTRB(onBack == null ? 20 : 8, MediaQuery.of(context).padding.top + 12, 20, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (onBack != null)
                  IconButton(
                    tooltip: 'Back',
                    icon: const Icon(Icons.chevron_left, size: 28),
                    onPressed: onBack,
                  ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppText.display(22)),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(subtitle!, style: AppText.caption, maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
            if (bottom != null) ...[
              const SizedBox(height: 14),
              Padding(padding: EdgeInsets.only(left: onBack == null ? 0 : 12), child: bottom!),
            ],
          ],
        ),
      ),
    );
  }
}

/// A field with its label above it, as in the mockups.
class LabeledField extends StatelessWidget {
  const LabeledField({super.key, required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(label, style: AppText.label.copyWith(fontSize: 12)),
        const SizedBox(height: 6),
        child,
      ],
    );
  }
}

/// A rounded filter chip ("All 18", "Pending 11").
class FilterPill extends StatelessWidget {
  const FilterPill({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.primary : AppColors.surface,
      shape: StadiumBorder(side: BorderSide(color: selected ? AppColors.primary : AppColors.inputBorder)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Text(label,
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w600, color: selected ? Colors.white : AppColors.textBody)),
        ),
      ),
    );
  }
}

/// The sticky footer with a top border that holds a screen's main buttons.
class BottomBar extends StatelessWidget {
  const BottomBar({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(top: false, child: Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 16), child: child)),
    );
  }
}

/// A tinted note / banner with an icon ("3 transactions waiting to sync  Review").
class NoteBanner extends StatelessWidget {
  const NoteBanner({super.key, required this.icon, required this.text, this.tone = Tone.info, this.action, this.onTap});
  final IconData icon;
  final String text;
  final Tone tone;
  final String? action;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final soft = tone == Tone.warning;
    final bg = soft ? AppColors.warningSoftBg : (tone == Tone.info ? AppColors.tint : tone.background);
    final fg = tone == Tone.info ? AppColors.textBody : tone.foreground;
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: soft ? const BorderSide(color: AppColors.warningBorder) : BorderSide.none,
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(icon, size: 20, color: tone == Tone.info ? AppColors.primary : fg),
              const SizedBox(width: 12),
              Expanded(child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: fg))),
              if (action != null) Text(action!, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}

/// − qty + with a typeable middle -- the Add order stepper.
class QtyStepper extends StatefulWidget {
  const QtyStepper({super.key, required this.value, required this.onChanged, this.fieldKey});
  final int value;
  final ValueChanged<int> onChanged;
  final Key? fieldKey;

  @override
  State<QtyStepper> createState() => _QtyStepperState();
}

class _QtyStepperState extends State<QtyStepper> {
  late final TextEditingController _text =
      TextEditingController(text: widget.value == 0 ? '' : widget.value.toString());

  @override
  void didUpdateWidget(covariant QtyStepper oldWidget) {
    super.didUpdateWidget(oldWidget);
    final shown = int.tryParse(_text.text) ?? 0;
    if (shown != widget.value) _text.text = widget.value == 0 ? '' : widget.value.toString();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _set(int v) {
    final next = v < 0 ? 0 : v;
    _text.text = next == 0 ? '' : next.toString();
    widget.onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    Widget square(String label, String tip, VoidCallback onTap, {required bool filled}) => SizedBox(
          width: 44,
          height: 44,
          child: Material(
            color: filled ? AppColors.primary : AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: filled ? BorderSide.none : const BorderSide(color: AppColors.inputBorder, width: 1.5),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onTap,
              child: Tooltip(
                message: tip,
                child: Center(
                  child: Text(label,
                      style: TextStyle(
                          fontSize: 20, fontWeight: FontWeight.w700, color: filled ? Colors.white : AppColors.primary)),
                ),
              ),
            ),
          ),
        );
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        square('−', 'Decrease quantity', () => _set(widget.value - 1), filled: false),
        SizedBox(
          width: 52,
          child: TextField(
            key: widget.fieldKey,
            controller: _text,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            style: AppText.display(17),
            decoration: const InputDecoration(
              hintText: '0',
              isDense: true,
              filled: false,
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(vertical: 10),
            ),
            onChanged: (v) => widget.onChanged(int.tryParse(v) ?? 0),
          ),
        ),
        square('+', 'Increase quantity', () => _set(widget.value + 1), filled: true),
      ],
    );
  }
}

/// The backend's full_name is "Last, First M" (e.g. "Dela Cruz, Juan S"); plain "First Last"
/// works too.
({String first, String last}) _nameParts(String fullName) {
  final name = fullName.trim();
  final comma = name.indexOf(',');
  if (comma >= 0) {
    final first = name.substring(comma + 1).trim().split(RegExp(r'\s+')).first;
    return (first: first, last: name.substring(0, comma).trim());
  }
  final parts = name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  return (first: parts.isEmpty ? '' : parts.first, last: parts.length > 1 ? parts.last : '');
}

/// "Juan" from "Dela Cruz, Juan S" or "Juan Dela Cruz".
String firstName(String fullName) => _nameParts(fullName).first;

/// "JD" from "Dela Cruz, Juan S".
String initials(String fullName) {
  final n = _nameParts(fullName);
  final text = '${n.first.isEmpty ? '' : n.first[0]}${n.last.isEmpty ? '' : n.last[0]}'.toUpperCase();
  return text.isEmpty ? '?' : text;
}

/// Morning / afternoon / evening, by the hour.
String greeting(DateTime now) => now.hour < 12 ? 'Good morning' : (now.hour < 18 ? 'Good afternoon' : 'Good evening');
