import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

import '../data/currencies.dart';
import '../theme/app_theme.dart';
import '../widgets/quran_player_overlay.dart';

class ZakatScreen extends StatefulWidget {
  const ZakatScreen({super.key});

  @override
  State<ZakatScreen> createState() => _ZakatScreenState();
}

class _ZakatScreenState extends State<ZakatScreen> {
  static const double _tolaToGram = 11.6638;
  static const double _troyOunceToGram = 31.1034768;

  static const double _nisabGoldGrams = 87.48;
  static const double _nisabSilverGrams = 612.36;

  static const String _kGoldPricePerGram = 'goldPricePerGram';
  static const String _kSilverPricePerGram = 'silverPricePerGram';

  static const String _kCashTotal = 'cashTotal';
  static const String _kCashWalletBank = 'cashWalletBank';
  static const String _kCashSavings = 'cashSavings';
  static const String _kLoansReceivable = 'loansReceivable';

  static const String _kInvestmentsTotal = 'investmentsTotal';
  static const String _kInvestmentsLongTerm = 'investmentsLongTerm';
  static const String _kInvestmentsTrading = 'investmentsTrading';

  static const String _kGoldWeight = 'goldWeight';
  static const String _kSilverWeight = 'silverWeight';

  static const String _kTradeGoods = 'tradeGoods';

  static const String _kLiabilitiesBillsSoon = 'liabilitiesBillsSoon';
  static const String _kLiabilitiesOwedNow = 'liabilitiesOwedNow';
  static const String _kLiabilitySupplierCreditDue = 'liabilitySupplierCreditDue';
  static const String _kLiabilitySalariesDue = 'liabilitySalariesDue';
  static const String _kLiabilityTaxesBillsDue = 'liabilityTaxesBillsDue';
  static const String _kLiabilityOtherDue = 'liabilityOtherDue';

  final Map<String, TextEditingController> _controllers = {
    // Defaults are only a starting point; prices are auto-fetched on open.
    _kGoldPricePerGram: TextEditingController(text: '21000'),
    _kSilverPricePerGram: TextEditingController(text: '260'),

    _kCashTotal: TextEditingController(),
    _kCashWalletBank: TextEditingController(),
    _kCashSavings: TextEditingController(),
    _kLoansReceivable: TextEditingController(),

    _kInvestmentsTotal: TextEditingController(),
    _kInvestmentsLongTerm: TextEditingController(),
    _kInvestmentsTrading: TextEditingController(),

    _kGoldWeight: TextEditingController(),
    _kSilverWeight: TextEditingController(),

    _kTradeGoods: TextEditingController(),

    _kLiabilitiesBillsSoon: TextEditingController(),
    _kLiabilitiesOwedNow: TextEditingController(),
    _kLiabilitySupplierCreditDue: TextEditingController(),
    _kLiabilitySalariesDue: TextEditingController(),
    _kLiabilityTaxesBillsDue: TextEditingController(),
    _kLiabilityOtherDue: TextEditingController(),
  };

  String _currency = 'PKR';
  String _goldUnit = 'grams';
  String _silverUnit = 'grams';

  bool _editPrices = false;
  bool _showCashDetails = false;
  bool _showInvestmentDetails = false;
  bool _showLiabilityDetails = false;
  bool _isBusiness = false;

  bool _ratesLoading = false;
  bool _pricesOverridden = false;
  bool _settingPrices = false;
  String? _ratesUpdatedLabel;

  double _assets = 0;
  double _liabilities = 0;
  double _net = 0;
  double _nisab = 0;
  String _nisabUsed = 'silver';
  double _due = 0;

  @override
  void initState() {
    super.initState();
    for (final controller in _controllers.values) {
      controller.addListener(_compute);
    }
    _controllers[_kGoldPricePerGram]?.addListener(_markPricesOverridden);
    _controllers[_kSilverPricePerGram]?.addListener(_markPricesOverridden);
    _compute();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fetchRates(showError: false);
    });
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _markPricesOverridden() {
    if (_settingPrices || !_editPrices) return;
    _pricesOverridden = true;
  }

  double _valueOf(String key) {
    final text = _controllers[key]?.text ?? '';
    return double.tryParse(text) ?? 0;
  }

  void _compute() {
    final goldPricePerGram = _valueOf(_kGoldPricePerGram);
    final silverPricePerGram = _valueOf(_kSilverPricePerGram);

    final cash = _showCashDetails ? _valueOf(_kCashWalletBank) + _valueOf(_kCashSavings) : _valueOf(_kCashTotal);
    final loansReceivable = _valueOf(_kLoansReceivable);
    final investments = _showInvestmentDetails ? _valueOf(_kInvestmentsLongTerm) + _valueOf(_kInvestmentsTrading) : _valueOf(_kInvestmentsTotal);
    final tradeGoods = _isBusiness ? _valueOf(_kTradeGoods) : 0.0;

    final goldWeight = _valueOf(_kGoldWeight);
    final silverWeight = _valueOf(_kSilverWeight);
    final goldGrams = _goldUnit == 'tola' ? goldWeight * _tolaToGram : goldWeight;
    final silverGrams = _silverUnit == 'tola' ? silverWeight * _tolaToGram : silverWeight;
    final metals = goldGrams * goldPricePerGram + silverGrams * silverPricePerGram;

    final liabilities = _showLiabilityDetails
        ? _valueOf(_kLiabilitySupplierCreditDue) +
            _valueOf(_kLiabilitySalariesDue) +
            _valueOf(_kLiabilityTaxesBillsDue) +
            _valueOf(_kLiabilityOtherDue)
        : _valueOf(_kLiabilitiesBillsSoon) + _valueOf(_kLiabilitiesOwedNow);

    final assets = cash + loansReceivable + investments + tradeGoods + metals;
    final netValue = assets - liabilities;
    final net = netValue < 0 ? 0.0 : netValue;

    final hasRates = goldPricePerGram > 0 && silverPricePerGram > 0;
    final nisabGold = hasRates ? goldPricePerGram * _nisabGoldGrams : 0.0;
    final nisabSilver = hasRates ? silverPricePerGram * _nisabSilverGrams : 0.0;
    final nisab = hasRates ? (nisabGold < nisabSilver ? nisabGold : nisabSilver) : 0.0;
    final nisabUsed = !hasRates ? 'silver' : (nisabGold < nisabSilver ? 'gold' : 'silver');

    final due = (hasRates && net >= nisab) ? net * 0.025 : 0.0;

    setState(() {
      _assets = assets;
      _liabilities = liabilities;
      _net = net;
      _nisab = nisab;
      _nisabUsed = nisabUsed;
      _due = due;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Zakat Calculator'),
        actions: [
          IconButton(icon: const Icon(Icons.info_outline), onPressed: _showInfoDialog),
        ],
      ),
      body: QuranPlayerOverlay(
        bottomOffset: MediaQuery.of(context).padding.bottom + 12,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _buildRatesCard(context),
            const SizedBox(height: 16),
            _buildCashCard(context),
            const SizedBox(height: 12),
            _buildInvestmentsCard(context),
            const SizedBox(height: 12),
            _buildMetalsCard(context),
            const SizedBox(height: 12),
            _buildTradeGoodsCard(context),
            const SizedBox(height: 12),
            _buildLiabilitiesCard(context),
            const SizedBox(height: 16),
            _buildSummaryCard(context),
          ],
        ),
      ),
    );
  }

  Widget _buildRatesCard(BuildContext context) {
    final goldPricePerGram = _valueOf(_kGoldPricePerGram);
    final silverPricePerGram = _valueOf(_kSilverPricePerGram);
    final currencyInfo = _currencyInfo(_currency);

    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Rates', style: Theme.of(context).textTheme.titleMedium)),
              if (_ratesLoading) const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              const SizedBox(width: 6),
              TextButton(
                onPressed: _ratesLoading ? null : () => _fetchRates(showError: true, force: true),
                child: Row(
                  children: const [
                    Text('Refresh'),
                    SizedBox(width: 6),
                    Icon(Icons.refresh, size: 18),
                  ],
                ),
              ),
            ],
          ),
          if (_ratesUpdatedLabel != null) ...[
            const SizedBox(height: 2),
            Text('Updated: $_ratesUpdatedLabel', style: Theme.of(context).textTheme.bodySmall),
          ],
          const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _rateTile(
                    'Gold price (per gram)',
                    goldPricePerGram > 0 ? '${_formatMoney(goldPricePerGram)} / g' : '--',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _rateTile(
                    'Silver price (per gram)',
                    silverPricePerGram > 0 ? '${_formatMoney(silverPricePerGram)} / g' : '--',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () {
                setState(() {
                  _editPrices = !_editPrices;
                });
              },
              child: Text(_editPrices ? 'Save edit' : 'Edit prices'),
            ),
          ),
          if (_editPrices) ...[
            _field('Gold price (per gram)', _kGoldPricePerGram),
            _field('Silver price (per gram)', _kSilverPricePerGram),
            if (_pricesOverridden)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'Tip: Most users do not need to set prices. Use refresh to auto-fill the latest prices.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
          const SizedBox(height: 4),
          InkWell(
            onTap: () => _pickCurrency(context),
            borderRadius: BorderRadius.circular(10),
            child: InputDecorator(
              decoration: const InputDecoration(labelText: 'Your currency'),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${currencyInfo.code}  ${currencyInfo.name}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCashCard(BuildContext context) {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('1. Cash', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          if (!_showCashDetails) _field('Total cash (wallet + bank + savings)', _kCashTotal),
          if (_showCashDetails) ...[
            _field('Cash in wallet and bank', _kCashWalletBank),
            _field('Savings (cash)', _kCashSavings),
          ],
          _field('Money you lent to others (you expect it back)', _kLoansReceivable),
        ],
      ),
    );
  }

  Widget _buildInvestmentsCard(BuildContext context) {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('2. Investments', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          if (!_showInvestmentDetails)
            _field('Investments you can sell (shares, mutual funds, crypto, etc.)', _kInvestmentsTotal),
          if (_showInvestmentDetails) ...[
            _field('Long term investments (optional)', _kInvestmentsLongTerm),
            _field('Trading investments (optional)', _kInvestmentsTrading),
          ],
          const SizedBox(height: 2),
          Text('Only include the part you own and can access.', style: Theme.of(context).textTheme.bodySmall),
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
              Expanded(flex: 3, child: _field('Gold you own (weight)', _kGoldWeight)),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<String>(
                  initialValue: _goldUnit,
                  style: const TextStyle(fontSize: 14, color: AppColors.ink),
                  decoration: const InputDecoration(
                    labelText: 'Unit',
                    labelStyle: TextStyle(fontSize: 13),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'grams', child: Text('grams', style: TextStyle(fontSize: 14))),
                    DropdownMenuItem(value: 'tola', child: Text('tola', style: TextStyle(fontSize: 14))),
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
              Expanded(flex: 3, child: _field('Silver you own (weight)', _kSilverWeight)),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: DropdownButtonFormField<String>(
                  initialValue: _silverUnit,
                  style: const TextStyle(fontSize: 14, color: AppColors.ink),
                  decoration: const InputDecoration(
                    labelText: 'Unit',
                    labelStyle: TextStyle(fontSize: 13),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'grams', child: Text('grams', style: TextStyle(fontSize: 14))),
                    DropdownMenuItem(value: 'tola', child: Text('tola', style: TextStyle(fontSize: 14))),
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
          Text('You can enter in grams or tola. (1 tola = 11.6638 g)', style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }

  Widget _buildTradeGoodsCard(BuildContext context) {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('4. Trade Goods', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            value: _isBusiness,
            onChanged: (value) {
              setState(() {
                _isBusiness = value;
              });
              _compute();
            },
            title: const Text('I run a business / I sell products'),
          ),
          if (_isBusiness) ...[
            const SizedBox(height: 6),
            _field("Business stock for sale (at today's selling price)", _kTradeGoods),
          ],
        ],
      ),
    );
  }

  Widget _buildLiabilitiesCard(BuildContext context) {
    return _buildCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('5. Liabilities (deduct)', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          if (!_showLiabilityDetails) ...[
            _field('Bills you must pay soon', _kLiabilitiesBillsSoon),
            _field('Money you owe people (due now)', _kLiabilitiesOwedNow),
          ],
          if (_showLiabilityDetails) ...[
            _field('Supplier credit due', _kLiabilitySupplierCreditDue),
            _field('Salaries due', _kLiabilitySalariesDue),
            _field('Taxes and bills due', _kLiabilityTaxesBillsDue),
            _field('Other due payments', _kLiabilityOtherDue),
          ],
          const SizedBox(height: 2),
          Text(
            'Important: Only deduct near-term debts (due soon), not a full multi-year loan balance.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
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
          Text(_statusText(), style: Theme.of(context).textTheme.bodySmall),
          if (_nisab > 0) ...[
            const SizedBox(height: 4),
            Text('Nisab used: $_nisabUsed', style: Theme.of(context).textTheme.bodySmall),
          ],
          Row(
            children: [
              OutlinedButton(
                onPressed: _reset,
                child: const Text('Reset'),
              ),
              const SizedBox(width: 12),
              ElevatedButton(
                onPressed: _due > 0 ? _copyDue : null,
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
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        style: const TextStyle(fontSize: 14),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(fontSize: 13),
        ),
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
    try {
      final formatter = NumberFormat.simpleCurrency(name: _currency);
      return formatter.format(value);
    } catch (_) {
      final number = NumberFormat('#,##0.00').format(value);
      return '$_currency $number';
    }
  }

  CurrencyInfo _currencyInfo(String code) {
    for (final c in kCurrencies) {
      if (c.code == code) return c;
    }
    return CurrencyInfo(code, code);
  }

  Future<void> _pickCurrency(BuildContext context) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _CurrencyPickerSheet(selectedCurrency: _currency),
    );

    if (!mounted || selected == null || selected == _currency) return;

    setState(() {
      _currency = selected;
      _pricesOverridden = false;
      _ratesUpdatedLabel = null;
    });
    _settingPrices = true;
    _controllers[_kGoldPricePerGram]?.clear();
    _controllers[_kSilverPricePerGram]?.clear();
    _settingPrices = false;
    _compute();

    final ok = await _fetchRates(showError: true, force: true);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _editPrices = true;
      });
    }
  }

  Future<bool> _fetchRates({required bool showError, bool force = false}) async {
    if (_ratesLoading) return false;
    if (!force && _pricesOverridden) return false;

    setState(() {
      _ratesLoading = true;
    });

    try {
      final uri = Uri.parse('https://data-asg.goldprice.org/dbXRates/${Uri.encodeComponent(_currency)}');
      final response = await http.get(uri);
      if (response.statusCode != 200) {
        throw Exception('Rates request failed (${response.statusCode})');
      }

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final items = (decoded['items'] as List<dynamic>?) ?? const [];
      final first = items.isNotEmpty ? items.first as Map<String, dynamic> : null;
      final xauPrice = (first?['xauPrice'] as num?)?.toDouble();
      final xagPrice = (first?['xagPrice'] as num?)?.toDouble();
      final dateLabel = decoded['date'] as String?;

      if (xauPrice == null || xagPrice == null) {
        throw Exception('Rates payload missing xauPrice/xagPrice');
      }

      final goldPerGram = xauPrice / _troyOunceToGram;
      final silverPerGram = xagPrice / _troyOunceToGram;

      if (!mounted) return false;

      _settingPrices = true;
      _controllers[_kGoldPricePerGram]?.text = goldPerGram.toStringAsFixed(2);
      _controllers[_kSilverPricePerGram]?.text = silverPerGram.toStringAsFixed(2);
      _settingPrices = false;

      setState(() {
        _ratesUpdatedLabel = _cleanDateLabel(dateLabel);
        _pricesOverridden = false;
      });
      _compute();
      return true;
    } catch (_) {
      if (!mounted) return false;
      if (showError) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not fetch prices. You can edit them manually.')),
        );
      }
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _ratesLoading = false;
        });
      }
    }
  }

  void _toggleCashDetails() {
    setState(() {
      _showCashDetails = !_showCashDetails;
    });

    if (_showCashDetails) {
      final total = _valueOf(_kCashTotal);
      if (total > 0) {
        _controllers[_kCashWalletBank]?.text = _formatInputNumber(total);
        _controllers[_kCashSavings]?.clear();
        _controllers[_kCashTotal]?.clear();
      }
    } else {
      final sum = _valueOf(_kCashWalletBank) + _valueOf(_kCashSavings);
      if (sum > 0) {
        _controllers[_kCashTotal]?.text = _formatInputNumber(sum);
      }
      _controllers[_kCashWalletBank]?.clear();
      _controllers[_kCashSavings]?.clear();
    }
    _compute();
  }

  void _toggleInvestmentDetails() {
    setState(() {
      _showInvestmentDetails = !_showInvestmentDetails;
    });

    if (_showInvestmentDetails) {
      final total = _valueOf(_kInvestmentsTotal);
      if (total > 0) {
        _controllers[_kInvestmentsLongTerm]?.text = _formatInputNumber(total);
        _controllers[_kInvestmentsTrading]?.clear();
        _controllers[_kInvestmentsTotal]?.clear();
      }
    } else {
      final sum = _valueOf(_kInvestmentsLongTerm) + _valueOf(_kInvestmentsTrading);
      if (sum > 0) {
        _controllers[_kInvestmentsTotal]?.text = _formatInputNumber(sum);
      }
      _controllers[_kInvestmentsLongTerm]?.clear();
      _controllers[_kInvestmentsTrading]?.clear();
    }
    _compute();
  }

  void _toggleLiabilityDetails() {
    setState(() {
      _showLiabilityDetails = !_showLiabilityDetails;
    });

    if (_showLiabilityDetails) {
      final bills = _valueOf(_kLiabilitiesBillsSoon);
      final owed = _valueOf(_kLiabilitiesOwedNow);
      if (bills > 0) {
        _controllers[_kLiabilityTaxesBillsDue]?.text = _formatInputNumber(bills);
      }
      if (owed > 0) {
        _controllers[_kLiabilityOtherDue]?.text = _formatInputNumber(owed);
      }
      _controllers[_kLiabilitiesBillsSoon]?.clear();
      _controllers[_kLiabilitiesOwedNow]?.clear();
    } else {
      final bills = _valueOf(_kLiabilityTaxesBillsDue);
      final owed = _valueOf(_kLiabilitySupplierCreditDue) + _valueOf(_kLiabilitySalariesDue) + _valueOf(_kLiabilityOtherDue);
      if (bills > 0) {
        _controllers[_kLiabilitiesBillsSoon]?.text = _formatInputNumber(bills);
      }
      if (owed > 0) {
        _controllers[_kLiabilitiesOwedNow]?.text = _formatInputNumber(owed);
      }
      _controllers[_kLiabilitySupplierCreditDue]?.clear();
      _controllers[_kLiabilitySalariesDue]?.clear();
      _controllers[_kLiabilityTaxesBillsDue]?.clear();
      _controllers[_kLiabilityOtherDue]?.clear();
    }
    _compute();
  }

  String _formatInputNumber(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value.toStringAsFixed(2);
  }

  String? _cleanDateLabel(String? label) {
    if (label == null) return null;
    final trimmed = label.replaceAll(' NY', '').replaceAll('NY', '').trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  String _statusText() {
    final goldPricePerGram = _valueOf(_kGoldPricePerGram);
    final silverPricePerGram = _valueOf(_kSilverPricePerGram);
    if (goldPricePerGram <= 0 || silverPricePerGram <= 0) {
      return 'Set gold and silver prices to calculate nisab.';
    }
    if (_net < _nisab) {
      return 'Below nisab threshold.';
    }
    return 'Zakat is due.';
  }

  void _copyDue() {
    Clipboard.setData(ClipboardData(text: _formatMoney(_due)));
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Copied')));
  }

  void _showInfoDialog() {
    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('About this calculator'),
          titleTextStyle: Theme.of(context).textTheme.titleMedium?.copyWith(color: AppColors.ink),
          contentTextStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.ink),
          content: const Text(
            'This is an estimate.\n\n'
            'Tips:\n'
            '- Only include assets you fully own and can access.\n'
            '- Only deduct near-term debts (due soon), not the full balance of long-term loans.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close')),
          ],
        );
      },
    );
  }

  void _reset() {
    for (final entry in _controllers.entries) {
      if (entry.key == _kGoldPricePerGram || entry.key == _kSilverPricePerGram) continue;
      entry.value.clear();
    }
    setState(() {
      _editPrices = false;
      _showCashDetails = false;
      _showInvestmentDetails = false;
      _showLiabilityDetails = false;
      _isBusiness = false;
    });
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

class _CurrencyPickerSheet extends StatefulWidget {
  const _CurrencyPickerSheet({required this.selectedCurrency});

  final String selectedCurrency;

  @override
  State<_CurrencyPickerSheet> createState() => _CurrencyPickerSheetState();
}

class _CurrencyPickerSheetState extends State<_CurrencyPickerSheet> {
  late final TextEditingController _searchController;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? kCurrencies
        : kCurrencies
            .where((c) => c.code.toLowerCase().contains(q) || c.name.toLowerCase().contains(q))
            .toList(growable: false);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 12),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.85,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Select currency', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              TextField(
                controller: _searchController,
                decoration: const InputDecoration(
                  labelText: 'Search',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (value) {
                  setState(() {
                    _query = value;
                  });
                },
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.separated(
                  itemCount: filtered.length,
                  separatorBuilder: (context, index) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final c = filtered[index];
                    return ListTile(
                      title: Text(c.code),
                      subtitle: Text(c.name),
                      trailing: c.code == widget.selectedCurrency ? const Icon(Icons.check) : null,
                      onTap: () => Navigator.pop(context, c.code),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
