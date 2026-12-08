class ParsedBankSms {
  const ParsedBankSms({
    required this.merchant,
    required this.amount,
    required this.isIncome,
    required this.pendingConfirmation,
  });

  final String merchant;
  final double? amount;
  final bool isIncome;
  final bool pendingConfirmation;
}

class BankSmsParser {
  static ParsedBankSms parse(String input) {
    final text = input.replaceAll(RegExp(r'\\s+'), ' ').trim();
    final upper = text.toUpperCase();

    final amountMatches = RegExp(
      r'(?<!\\d)(\\d{1,3}(?:\\.\\d{3})*,\\d{2}|\\d+[.,]\\d{2})(?!\\d)',
    ).allMatches(text).toList();
    double? amount;
    if (amountMatches.isNotEmpty) {
      amount = double.tryParse(
        amountMatches.last.group(0)!.replaceAll('.', '').replaceAll(',', '.'),
      );
    }

    var merchant = '';
    final markers = ['COMPRA EN ', 'PAGO EN ', 'COMERCIO:', 'ESTABLECIMIENTO:'];
    for (final marker in markers) {
      final index = upper.indexOf(marker);
      if (index >= 0) {
        merchant = text.substring(index + marker.length);
        merchant = merchant.split(RegExp(r'\\s+(?:POR|POR IMPORTE|IMPORTE)\\s+', caseSensitive: false)).first;
        merchant = merchant.split(RegExp(r'[,;]')).first.trim();
        break;
      }
    }

    final isIncome = [
      'ABONO', 'INGRESO', 'NOMINA', 'NÓMINA', 'TRANSFERENCIA RECIBIDA',
    ].any(upper.contains);
    final pending = [
      'PARA CONFIRMAR', 'CONFIRMA TU COMPRA', 'CODIGO DE CONFIRMACION',
      'CÓDIGO DE CONFIRMACIÓN', 'INTRODUCE ESTE CODIGO',
      'INTRODUCE ESTE CÓDIGO',
    ].any(upper.contains);

    return ParsedBankSms(
      merchant: merchant,
      amount: amount,
      isIncome: isIncome,
      pendingConfirmation: pending,
    );
  }

  // Never retain one-time verification codes in local movement history.
  static String sanitize(String input) {
    return input
        .replaceAll(
          RegExp(r'((?:c[oó]digo|code)\\s*(?:de\\s*)?(?:confirmaci[oó]n|seguridad)?\\s*[:=]?\\s*)\\d{4,8}', caseSensitive: false),
          r'$1[OCULTO]',
        )
        .replaceAll(
          RegExp(r'(introduce\\s+este\\s+c[oó]digo\\s+)\\d{4,8}', caseSensitive: false),
          r'$1[OCULTO]',
        );
  }
}
