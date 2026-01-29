import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../theme/app_theme.dart';
import '../widgets/quran_player_overlay.dart';

class ZakatScreen extends StatefulWidget {
  const ZakatScreen({super.key});

  @override
  State<ZakatScreen> createState() => _ZakatScreenState();
}

class _ZakatScreenState extends State<ZakatScreen> {
  final Map<String, TextEditingController> _controllers = {
    'cash': TextEditingController(),
    'savings': TextEditingController(),
    'loans': TextEditingController(),
    'investments': TextEditingController(),
    'goldWeight': TextEditingController(),
    'silverWeight': TextEditingController(),
    'trade': TextEditingController(),
    'liabilityCredit': TextEditingController(),
    'liabilityWages': TextEditingController(),
    'liabilityBills': TextEditingController(),
    'liabilityOther': TextEditingController(),
  };

  String _currency = 'PKR';
  String _goldUnit = 'grams';
  String _silverUnit = 'grams';
  bool _hawl = false;

  double _assets = 0;
  double _liabilities = 0;
  double _net = 0;
  double _nisab = 0;
  double _due = 0;

  static const double _goldRate = 21000;
  static const double _silverRate = 260;
  static const double _tolaToGram = 11.6638;

  @override
  void initState() {
    super.initState();
    for (final controller in _controllers.values) {
      controller.addListener(_compute);
    }
    _compute();
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  double _valueOf(String key) {
    final text = _controllers[key]?.text ?? '';
    return double.tryParse(text) ?? 0;
  }

  void _compute() {
    final cash = _valueOf('cash') + _valueOf('savings') + _valueOf('loans') + _valueOf('investments') + _valueOf('trade');

    final goldWeight = _valueOf('goldWeight');
    final silverWeight = _valueOf('silverWeight');
    final goldGrams = _goldUnit == 'tola' ? goldWeight * _tolaToGram : goldWeight;
    final silverGrams = _silverUnit == 'tola' ? silverWeight * _tolaToGram : silverWeight;
    final metals = goldGrams * _goldRate + silverGrams * _silverRate;

    final liabilities = _valueOf('liabilityCredit') +
        _valueOf('liabilityWages') +
        _valueOf('liabilityBills') +
        _valueOf('liabilityOther');

    final assets = cash + metals;
    final netValue = assets - liabilities;
    final net = netValue < 0 ? 0.0 : netValue;

    final nisabGold = _goldRate * 87.48;
    final nisabSilver = _silverRate * 612.36;
    final nisab = nisabGold < nisabSilver ? nisabGold : nisabSilver;

    setState(() {
      _assets = assets;
      _liabilities = liabilities;
      _net = net;
      _nisab = nisab;
      _due = net >= nisab ? net * 0.025 : 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Zakat Calculator'),
        actions: [
          IconButton(icon: const Icon(Icons.info_outline), onPressed: () {}),
        ],
      ),
      body: QuranPlayerOverlay(
        bottomOffset: MediaQuery.of(context).padding.bottom + 12,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildRatesCard(context),
            const SizedBox(height: 16),
            _buildInputCard('1. Cash', [
              _field('Cash in hand & bank', 'cash'),
              _field('Cash savings', 'savings'),
              _field('Loans given out', 'loans'),
            ]),
            const SizedBox(height: 12),
            _buildInputCard('2. Investments', [
              _field('Investments and shares', 'investments'),
            ]),
            const SizedBox(height: 12),
            _buildMetalsCard(context),
            const SizedBox(height: 12),
            _buildInputCard('4. Trade Goods', [
              _field('Value of stock intended for sale', 'trade'),
            ]),
            const SizedBox(height: 12),
            _buildInputCard('5. Liabilities (deduct)', [
              _field('Goods bought on credit', 'liabilityCredit'),
              _field('Wages due', 'liabilityWages'),
              _field('Taxes, rent, utilities due', 'liabilityBills'),
              _field('Other liabilities', 'liabilityOther'),
            ]),
            const SizedBox(height: 16),
            _buildSummaryCard(context),
          ],
        ),
      ),
    );
  }

  Widget _buildRatesCard(BuildContext context) {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Rates', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _rateTile('Gold rate', 'PKR 21,000 / gram'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _rateTile('Silver rate', 'PKR 260 / gram'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _currency,
            decoration: const InputDecoration(labelText: 'Currency'),
            items: const [
              DropdownMenuItem(value: 'PKR', child: Text('PKR')),
              DropdownMenuItem(value: 'USD', child: Text('USD')),
            ],
            onChanged: (value) {
              if (value == null) return;
              setState(() {
                _currency = value;
              });
            },
          ),
        ],
      ),
    );
  }

  Widget _buildMetalsCard(BuildContext context) {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('3. Gold & Silver', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _field('Gold weight', 'goldWeight')),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _goldUnit,
                  decoration: const InputDecoration(labelText: 'Unit'),
                  items: const [
                    DropdownMenuItem(value: 'grams', child: Text('grams')),
                    DropdownMenuItem(value: 'tola', child: Text('tola')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _goldUnit = value;
                    });
                    _compute();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _field('Silver weight', 'silverWeight')),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _silverUnit,
                  decoration: const InputDecoration(labelText: 'Unit'),
                  items: const [
                    DropdownMenuItem(value: 'grams', child: Text('grams')),
                    DropdownMenuItem(value: 'tola', child: Text('tola')),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _silverUnit = value;
                    });
                    _compute();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text('1 tola = 11.6638 grams', style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  Widget _buildInputCard(String title, List<Widget> fields) {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          ...fields,
        ],
      ),
    );
  }

  Widget _buildSummaryCard(BuildContext context) {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Zakat Summary', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          _summaryRow('Total assets', _formatMoney(_assets)),
          _summaryRow('Total liabilities', _formatMoney(_liabilities)),
          _summaryRow('Net zakatable wealth', _formatMoney(_net)),
          _summaryRow('Nisab threshold', _formatMoney(_nisab)),
          _summaryRow('Zakat due (2.5%)', _formatMoney(_due)),
          const SizedBox(height: 8),
          Text(
            _net >= _nisab ? 'Zakat is due if hawl is met.' : 'Below nisab threshold.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _hawl,
            onChanged: (value) {
              setState(() {
                _hawl = value ?? false;
              });
            },
            title: const Text('I have owned this wealth for one lunar year (hawl)'),
          ),
          Row(
            children: [
              OutlinedButton(
                onPressed: _reset,
                child: const Text('Reset'),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: () {},
                child: const Text('Copy amount'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _field(String label, String key) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextField(
        controller: _controllers[key],
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
      ),
    );
  }

  Widget _rateTile(String title, String value) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surfaceStrong,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: const TextStyle(fontSize: 12, color: AppColors.inkMuted)),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  String _formatMoney(double value) {
    final formatter = NumberFormat.simpleCurrency(name: _currency);
    return formatter.format(value);
  }

  void _reset() {
    for (final controller in _controllers.values) {
      controller.clear();
    }
    _compute();
  }

  Widget _buildCard({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: child,
    );
  }
}

