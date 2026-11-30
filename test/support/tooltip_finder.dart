import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Finds the labeled control even when Rollrise hides tooltip popups.
///
/// Flutter's built-in finder searches RawTooltip, which TooltipVisibility
/// removes. The Tooltip widget retains the control's configured label.
Finder findTooltip(Pattern message, {bool skipOffstage = true}) =>
    find.byWidgetPredicate(
      (widget) {
        if (widget is! Tooltip) return false;
        final label = widget.message ?? widget.richMessage?.toPlainText() ?? '';
        return message is RegExp ? message.hasMatch(label) : message == label;
      },
      description: 'control with tooltip "$message"',
      skipOffstage: skipOffstage,
    );
