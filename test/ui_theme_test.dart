import 'package:balance_arcade/menu_design.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the original deep teal palette is the only theme', () {
    expect(UiTheme.values, [UiTheme.deepTeal]);
    expect(UiTheme.named('plumDusk'), UiTheme.deepTeal);
    expect(currentUiTheme, UiTheme.deepTeal);
    expect(uiPalette.accent, const Color(0xFFE9C47C));
  });
}
