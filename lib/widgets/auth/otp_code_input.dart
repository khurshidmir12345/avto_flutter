import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 4 xonali kod kiritish: bitta yashirin TextField + ko'rinadigan kataklar.
/// SMS autofill va paste ishlaydi; to'lganda [onCompleted] chaqiriladi.
class OtpCodeInput extends StatefulWidget {
  final int length;
  final TextEditingController controller;
  final ValueChanged<String> onCompleted;
  final bool hasError;
  final bool enabled;

  const OtpCodeInput({
    super.key,
    required this.controller,
    required this.onCompleted,
    this.length = 4,
    this.hasError = false,
    this.enabled = true,
  });

  @override
  State<OtpCodeInput> createState() => _OtpCodeInputState();
}

class _OtpCodeInputState extends State<OtpCodeInput> {
  final _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
    _focusNode.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onChanged() {
    setState(() {});
    final text = widget.controller.text;
    if (text.length == widget.length) widget.onCompleted(text);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final code = widget.controller.text;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _focusNode.requestFocus(),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Yashirin input — klaviatura, autofill va paste uchun
          Opacity(
            opacity: 0,
            child: SizedBox(
              height: 1,
              child: TextField(
                controller: widget.controller,
                focusNode: _focusNode,
                enabled: widget.enabled,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                maxLength: widget.length,
                showCursor: false,
                enableInteractiveSelection: false,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(counterText: '', border: InputBorder.none),
              ),
            ),
          ),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(widget.length, (i) {
              final filled = i < code.length;
              final active = _focusNode.hasFocus && i == code.length.clamp(0, widget.length - 1);
              final borderColor = widget.hasError
                  ? scheme.error
                  : active
                      ? scheme.primary
                      : filled
                          ? scheme.primary.withValues(alpha: 0.35)
                          : scheme.outlineVariant;

              return AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                margin: const EdgeInsets.symmetric(horizontal: 6),
                width: 62,
                height: 68,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: filled
                      ? scheme.primary.withValues(alpha: 0.06)
                      : scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: borderColor, width: active || widget.hasError ? 2 : 1.2),
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 140),
                  transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                  child: Text(
                    filled ? code[i] : '',
                    key: ValueKey('$i-${filled ? code[i] : ''}'),
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}
