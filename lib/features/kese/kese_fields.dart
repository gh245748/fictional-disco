import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../ui/theme.dart';
import 'money_entry_sheet.dart';

/// [text] as a whole number in [min]..[max], else null.
int? _intIn(String text, int min, int max) {
  final v = int.tryParse(text.trim());
  return v != null && v >= min && v <= max ? v : null;
}

/// The payday: a day of the month, 1..31 (short months use their last day).
int? parsePayday(String text) => _intIn(text, 1, 31);

/// Working hours per month: at most every hour of a 31-day month.
int? parseMonthlyHours(String text) => _intIn(text, 1, 744);

/// "Maaş günü", as in the setup and Ayarlar → Kese. [key] goes on the
/// [TextField] itself.
Widget paydayField({
  Key? key,
  required TextEditingController controller,
  ValueChanged<String>? onChanged,
}) => _numberField(
  key: key,
  controller: controller,
  label: 'Maaş günü',
  helper: 'Ayın kaçında yatar (1–31). Kısa aylarda ayın son günü sayılır.',
  parse: parsePayday,
  maxLength: 2,
  onChanged: onChanged,
);

/// "Aylık çalışma saatin", as in the setup and Ayarlar → Kese. [key] goes
/// on the [TextField] itself.
Widget monthlyHoursField({
  Key? key,
  required TextEditingController controller,
  ValueChanged<String>? onChanged,
}) => _numberField(
  key: key,
  controller: controller,
  label: 'Aylık çalışma saatin',
  helper: 'Terazi bir fiyatı kaç saatlik emeğin olarak da gösterir.',
  parse: parseMonthlyHours,
  maxLength: 3,
  onChanged: onChanged,
);

/// A whole number on the number pad. A non-empty text that [parse] rejects
/// repeats the helper as a calm, muted error (never the theme's red).
Widget _numberField({
  Key? key,
  required TextEditingController controller,
  required String label,
  required String helper,
  required int? Function(String) parse,
  required int maxLength,
  ValueChanged<String>? onChanged,
}) {
  final text = controller.text;
  final invalid = text.isNotEmpty && parse(text) == null;
  return CalmErrors(
    child: TextField(
      key: key,
      controller: controller,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      maxLength: maxLength,
      style: MeskType.body15,
      decoration: calmErrors(
        InputDecoration(
          labelText: label,
          helperText: helper,
          helperMaxLines: 3,
          errorText: invalid ? helper : null,
          counterText: '',
        ),
      ),
      onChanged: onChanged,
    ),
  );
}
