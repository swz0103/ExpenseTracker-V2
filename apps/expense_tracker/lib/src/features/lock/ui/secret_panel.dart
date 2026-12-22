import 'package:flutter/material.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import '../../../core/platform/ledger_keys.dart';
import '../../../core/messages/key_messages.dart';
import '../../../core/diagnostics/error_log.dart';

/// Asks for a secret to set (twice), the current password first when
/// [askCurrent], or only the current password when not [askNew]. The
/// panel itself calls [submit] and stays open with every field as typed
/// when something is wrong, saying what under the fields: the new ones
/// differ, a new one is against the password rule, the current one is
/// wrong. Pops true once [submit] went through.
class SecretPanel extends StatefulWidget {
  const SecretPanel({
    super.key,
    required this.glyph,
    required this.color,
    required this.title,
    required this.detail,
    required this.askCurrent,
    required this.action,
    required this.submit,
    required this.refuse,
    this.askNew = true,
    this.actionKey,
    this.extra,
  });

  final Glyph glyph;
  final Color color;
  final String title;
  final String detail;
  final bool askCurrent;
  final bool askNew;
  final String action;
  final Key? actionKey;

  /// Does the change with the current and the new secret; throws when it
  /// cannot ([KeyRefused] says why in words).
  final Future<void> Function(String current, String next) submit;

  /// Why a new secret cannot be set, or null (the password rule).
  final String? Function(String secret) refuse;

  /// Another button beside the main one, such as 停用.
  final Widget? extra;

  @override
  State<SecretPanel> createState() => _SecretPanelState();
}

class _SecretPanelState extends State<SecretPanel> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  String? _problem;
  var _busy = false;

  @override
  void dispose() {
    _current.dispose();
    _next.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (widget.askNew) {
      if (_next.text != _again.text) {
        setState(() => _problem = KeyWords.mismatch);
        return;
      }
      if (widget.refuse(_next.text) case final refusal?) {
        setState(() => _problem = refusal);
        return;
      }
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await widget.submit(_current.text, _next.text);
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(widget.title, error, stack);
      if (mounted) {
        setState(() {
          _busy = false;
          _problem = refusalWords(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    Widget field(TextEditingController controller, String label) => Padding(
      padding: const EdgeInsets.only(bottom: Space.s2),
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          Space.s4,
          Space.s2,
          Space.s4,
          Space.s1,
        ),
        decoration: BoxDecoration(
          color: tintOf(color, 0.14),
          borderRadius: BorderRadius.circular(Radii.large),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Read once, as the field's name: its hint carries the words.
            ExcludeSemantics(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: TextSize.small,
                  fontWeight: FontWeight.w700,
                  color: deepOf(color),
                ),
              ),
            ),
            PasswordField(controller: controller, hint: label, plain: true),
          ],
        ),
      ),
    );
    final extra = widget.extra;
    return CenterPanel(
      glyph: widget.glyph,
      color: color,
      title: widget.title,
      detail: widget.detail,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.askCurrent) field(_current, KeyWords.currentPassword),
          if (widget.askNew) ...[
            field(_next, KeyWords.newPassword),
            field(_again, KeyWords.again),
          ],
          if (_problem case final problem?) Text(problem, style: dangerText),
        ],
      ),
      actions: [
        PanelButton(
          Words.cancel,
          onTap: _busy ? null : () => Navigator.of(context).pop(),
        ),
        ?extra,
        PanelButton(
          widget.action,
          key: widget.actionKey,
          color: color,
          onTap: _busy ? null : _submit,
        ),
      ],
    );
  }
}

/// What the person is told of [error]: the keys' own words when they
/// refused, general ones otherwise.
String refusalWords(Object error) =>
    // Exception to error words: a KeyRefused's message is the app's own
    // sentence (backup_manager.dart).
    error is KeyRefused ? error.message : KeyWords.notDone;
