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
    final text = input.replaceAll(RegExp(r'\s+'), ' ').trim();
    final upper = text.toUpperCase();

    final numberPattern = r'(\d{1,3}(?:\.\d{3})*,\d{2}|\d+[.,]\d{2})';
    final currencyMatches = RegExp(
      '$numberPattern\\s*(?:EUR|€)|(?:EUR|€)\\s*$numberPattern',
      caseSensitive: false,
    ).allMatches(text).toList();
    final amountMatches = currencyMatches.isNotEmpty
        ? currencyMatches
        : RegExp('(?<!\\d)$numberPattern(?!\\d)').allMatches(text).toList();
    double? amount;
    if (amountMatches.isNotEmpty) {
      final match = amountMatches.last;
      final rawAmount = match.group(1) ?? match.group(2);
      if (rawAmount != null) {
        amount = double.tryParse(
          rawAmount.replaceAll('.', '').replaceAll(',', '.'),
        );
      }
    }

    var merchant = '';
    final merchantPatterns = [
      RegExp(r'(?:ESTABLECIMIENTO|COMERCIO)\\s*[:\\-]\\s*([^,;\\n]+)', caseSensitive: false),
      RegExp(r'(?:COMPRA|PAGO|OPERACI[ÓO]N)(?:\\s+REALIZAD[OA])?(?:\\s+CON\\s+TARJETA)?\\s+(?:EN|A)\\s+([^,;\\n]+)', caseSensitive: false),
      RegExp(r'(?:COMPRA EN |PAGO EN )([^,;\\n]+)', caseSensitive: false),
    ];
    for (final pattern in merchantPatterns) {
      final match = pattern.firstMatch(text);
      if (match != null) {
        merchant = match.group(1)!.trim();
        merchant = merchant.split(RegExp(r'\\s+(?:POR|POR IMPORTE|IMPORTE)\\s+', caseSensitive: false)).first;
        merchant = merchant.replaceFirst(RegExp(r'\\s+\\d+[.,]\\d{2}.*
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
          RegExp(r'((?:c[oó]digo|code)\s*(?:de\s*)?(?:confirmaci[oó]n|seguridad)?\s*[:=]?\s*)\d{4,8}', caseSensitive: false),
          r'$1[OCULTO]',
        )
        .replaceAll(
          RegExp(r'(introduce\s+este\s+c[oó]digo\s+)\d{4,8}', caseSensitive: false),
          r'$1[OCULTO]',
        );
  }
}
), '').trim();
        if (merchant.isNotEmpty) break;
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
          RegExp(r'((?:c[oó]digo|code)\s*(?:de\s*)?(?:confirmaci[oó]n|seguridad)?\s*[:=]?\s*)\d{4,8}', caseSensitive: false),
          r'$1[OCULTO]',
        )
        .replaceAll(
          RegExp(r'(introduce\s+este\s+c[oó]digo\s+)\d{4,8}', caseSensitive: false),
          r'$1[OCULTO]',
        );
  }
}
