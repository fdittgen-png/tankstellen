// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_text.dart';

/// Numeric input row used by the Add-Fill-Up form for the three required
/// quantities: liters, total cost, and odometer reading. Each instance is
/// a [TextFormField] with:
///
///   * a numeric keyboard that accepts decimals
///   * a digit/`.`/`,` filter so invalid characters are blocked at input
///     time instead of being caught by the validator after submit
///   * a label and prefix icon supplied by the caller
///   * the caller's [validator] (typically the screen's positive-number
///     validator)
///
/// Pulled out of `add_fill_up_screen.dart` so the screen's `build`
/// method drops the three nearly-identical inline blocks and so the
/// digit-filter / validator wiring can be exercised by widget tests in
/// isolation.
class FillUpNumericField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final FormFieldValidator<String>? validator;

  /// #3899 — provenance note under the field ("Pre-filled from your
  /// last fill-up"); null renders no helper line.
  final String? helperText;

  const FillUpNumericField({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    this.validator,
    this.helperText,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      style: AppText.title(context).copyWith(
        fontWeight: FontWeight.w700,
        fontFeatures: const [AppText.tabularFigures],
      ),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
      ],
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon),
        helperText: helperText,
        helperMaxLines: 2,
      ),
      validator: validator,
    );
  }
}
