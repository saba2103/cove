import 'package:flutter/material.dart';

import '../add/v3_inline_mono_text.dart';
import '../commitments/loans_maths.dart';
import '../theme/v3_tokens.dart';
import '../theme/v3_type.dart';

/// The key of a joint loan row's sub-line in a person's view (`V3.15e`).
ValueKey<String> loanRowPartKey(String loanId) =>
    ValueKey<String>('v3_loan_row_part_$loanId');

/// [base] plus the row's part in a person's view: "Home loan · Half of
/// ₹9,000" (`V3.15e`, change log 16), digits in mono.
String loanRowSubText(LoanSummaryItem loan, String base) {
  final part = loan.viewPartLabel;
  return part == null ? base : '$base · $part';
}

/// A loan row's sub-line: plain [base], or [base] with the part of a joint
/// loan in a person's view.
class V3LoanRowSubLine extends StatelessWidget {
  final LoanSummaryItem loan;
  final String base;

  const V3LoanRowSubLine({super.key, required this.loan, required this.base});

  @override
  Widget build(BuildContext context) {
    final prose = V3Text.secondary.copyWith(color: V3Colors.graphite);
    if (loan.viewPartLabel == null) return Text(base, style: prose);
    return V3InlineMonoText(
      key: loanRowPartKey(loan.subscription.id),
      text: loanRowSubText(loan, base),
      proseStyle: prose,
      monoStyle: V3Text.monoRow
          .copyWith(fontWeight: FontWeight.w400, color: V3Colors.graphite)
          .withBoldText(MediaQuery.boldTextOf(context)),
    );
  }
}
