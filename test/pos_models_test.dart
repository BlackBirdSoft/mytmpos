import 'package:flutter_test/flutter_test.dart';
import 'package:mytmpos/core/auth/auth_secure_storage.dart';
import 'package:mytmpos/features/pos/data/pos_local_repository.dart';
import 'package:mytmpos/features/pos/domain/pos_models.dart';

void main() {
  test('parses POS options, server quote, and confirmed receipt', () {
    final options = PosConfiguration.fromJson({
      'location': {'id': 9, 'name': 'Boutique centre'},
      'currency': {'code': 'XAF', 'symbol': 'FCFA'},
      'customers': [
        {'id': 12, 'name': 'Client', 'reference': 'C-12', 'is_default': false},
      ],
      'default_customer_id': 3,
      'taxes': [
        {'id': 4, 'name': 'TVA', 'amount': 19.25},
      ],
      'payment_methods': [
        {'code': 'cash', 'name': 'Espèces'},
      ],
      'permissions': {
        'edit_price': true,
        'edit_discount': false,
        'close_register': true,
      },
      'cash_register': {
        'status': 'open',
        'id': 42,
        'opened_at': '2026-12-01T10:00:00Z',
        'requires_single_register': false,
      },
      'subscription_active': true,
    });

    expect(options.locationName, 'Boutique centre');
    expect(options.currencySymbol, 'FCFA');
    expect(options.defaultCustomerId, 3);
    expect(options.canEditPrice, isTrue);
    expect(options.canEditDiscount, isFalse);
    expect(options.registerOpen, isTrue);
    expect(options.registerId, 42);
    expect(options.canCloseRegister, isTrue);
    expect(options.paymentMethods.single.code, 'cash');

    final quote = _quote();
    final parsedQuote = PosQuote.fromJson(quote);
    expect(parsedQuote.total, 100);
    expect(parsedQuote.items.single.quantity, 2);
    expect(parsedQuote.items.single.lotId, 14);
    expect(parsedQuote.items.single.serialNumbers, ['SN-1', 'SN-2']);
    expect(parsedQuote.customerName, 'Client');

    final receipt = PosReceipt.fromJson({
      'id': 52,
      'reference': 'INV-52',
      'occurred_at': '2026-12-01T10:00:00Z',
      'customer': {'id': 12, 'name': 'Client'},
      'items': quote['items'],
      'totals': quote['totals'],
      'paid': 100,
      'due': 0,
      'payment_status': 'paid',
      'payments': [
        {'method': 'cash', 'amount': 100},
      ],
      'currency': quote['currency'],
    });
    expect(receipt.reference, 'INV-52');
    expect(receipt.quote.total, 100);
    expect(receipt.paid, 100);
    expect(receipt.due, 0);
  });

  test('rejects malformed or incomplete server quote data', () {
    expect(
      () => PosQuote.fromJson({'items': [], 'totals': {}}),
      throwsFormatException,
    );
  });

  test('clears cached POS options during a local business reset', () async {
    final storage = _MemorySecretStorage();
    await storage.write('mytmpos.pos.options.4.9', 'cached');
    await storage.write('mytmpos.unrelated', 'preserved');
    final repository = PosLocalRepository(storage: storage);

    await repository.clearLocalBusinessData();

    expect(await storage.read('mytmpos.pos.options.4.9'), isNull);
    expect(await storage.read('mytmpos.unrelated'), 'preserved');
    expect(await repository.hasUnsynchronizedOperations(), isFalse);
  });
}

class _MemorySecretStorage implements AuthSecretStorage {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<Map<String, String>> readAll() async => Map.from(values);

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}

Map<String, dynamic> _quote() => {
  'location_id': 9,
  'customer': {'id': 12, 'name': 'Client'},
  'items': [
    {
      'variation_id': 31,
      'name': 'Produit',
      'sku': 'SKU-31',
      'quantity': 2,
      'lot_no_line_id': 14,
      'serial_numbers': ['SN-1', 'SN-2'],
      'unit_price': 50,
      'unit_price_inc_tax': 50,
      'line_discount_type': null,
      'line_discount_amount': 0,
      'subtotal_ex_tax': 100,
      'tax': 0,
      'total': 100,
    },
  ],
  'totals': {
    'subtotal': 100,
    'line_tax': 0,
    'discount': 0,
    'tax': 0,
    'shipping': 0,
    'additional_charges': 0,
    'final_total': 100,
  },
  'additional_charges': [],
  'currency': {'code': 'XAF', 'symbol': 'FCFA'},
  'generated_at': '2026-12-01T10:00:00Z',
};
