import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../core/localization/app_localizations.dart';
import '../domain/product_catalog_models.dart';

class ProductBarcodeLookupResult {
  const ProductBarcodeLookupResult.found(this.product) : error = null;

  const ProductBarcodeLookupResult.notFound() : product = null, error = null;

  const ProductBarcodeLookupResult.failed(this.error) : product = null;

  final CatalogProduct? product;
  final String? error;
}

class ProductBarcodeScannerScreen extends StatefulWidget {
  const ProductBarcodeScannerScreen({required this.onLookup, super.key});

  final Future<ProductBarcodeLookupResult> Function(String code) onLookup;

  @override
  State<ProductBarcodeScannerScreen> createState() =>
      _ProductBarcodeScannerScreenState();
}

class _ProductBarcodeScannerScreenState
    extends State<ProductBarcodeScannerScreen> {
  late final MobileScannerController _cameraController =
      MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
        formats: const [
          BarcodeFormat.ean13,
          BarcodeFormat.ean8,
          BarcodeFormat.upcA,
          BarcodeFormat.upcE,
          BarcodeFormat.code128,
          BarcodeFormat.qrCode,
        ],
      );
  final _codeController = TextEditingController();
  bool _isLookingUp = false;
  String? _activeCode;
  String? _lastCameraCode;
  DateTime? _lastCameraScanAt;
  ProductBarcodeLookupResult? _lookupResult;

  @override
  void dispose() {
    _codeController.dispose();
    unawaited(_cameraController.dispose());
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    final code = capture.barcodes
        .map((barcode) => barcode.rawValue?.trim())
        .whereType<String>()
        .where((value) => value.isNotEmpty)
        .firstOrNull;
    if (code != null) {
      unawaited(_lookupCode(code, fromCamera: true));
    }
  }

  Future<void> _lookupCode(String value, {bool fromCamera = false}) async {
    final code = value.trim();
    if (code.isEmpty || _isLookingUp) {
      return;
    }
    final now = DateTime.now();
    if (fromCamera &&
        code == _lastCameraCode &&
        _lastCameraScanAt != null &&
        now.difference(_lastCameraScanAt!) < const Duration(seconds: 2)) {
      return;
    }
    if (fromCamera) {
      _lastCameraCode = code;
      _lastCameraScanAt = now;
    }

    setState(() {
      _isLookingUp = true;
      _activeCode = code;
      _codeController.text = code;
      _lookupResult = null;
    });
    try {
      final result = await widget.onLookup(code);
      if (mounted) {
        setState(() => _lookupResult = result);
      }
    } on Exception catch (error) {
      if (mounted) {
        setState(
          () => _lookupResult = ProductBarcodeLookupResult.failed(
            error.toString(),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLookingUp = false);
      }
    }
  }

  Future<void> _toggleFlash() async {
    try {
      await _cameraController.toggleTorch();
    } on Exception catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.toString())));
      }
    }
  }

  Widget _lookupFeedback(BuildContext context, AppLocalizations strings) {
    if (_isLookingUp) {
      return ListTile(
        leading: const SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        title: Text(strings.text('scannerLookupLoading')),
        subtitle: Text(_activeCode ?? ''),
      );
    }

    final result = _lookupResult;
    if (result == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          strings.text('scannerInstruction'),
          textAlign: TextAlign.center,
        ),
      );
    }

    final product = result.product;
    if (product != null) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.check_circle_outline),
          title: Text(
            product.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(_activeCode ?? ''),
          trailing: IconButton(
            tooltip: strings.text('scannerOpenProduct'),
            onPressed: () => Navigator.of(context).pop(product),
            icon: const Icon(Icons.open_in_new),
          ),
          onTap: () => Navigator.of(context).pop(product),
        ),
      );
    }

    final message = result.error;
    return Card(
      color: message == null
          ? Theme.of(context).colorScheme.surfaceContainerHighest
          : Theme.of(context).colorScheme.errorContainer,
      child: ListTile(
        leading: Icon(
          message == null ? Icons.help_outline : Icons.error_outline,
        ),
        title: Text(
          message == null
              ? strings.text('scannerLookupUnknown')
              : strings.text('scannerLookupFailed'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          message ?? _activeCode ?? '',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(strings.text('scannerTitle')),
        actions: [
          ValueListenableBuilder<MobileScannerState>(
            valueListenable: _cameraController,
            builder: (context, state, _) => IconButton(
              tooltip: strings.text('scannerFlash'),
              onPressed: state.torchState == TorchState.unavailable
                  ? null
                  : _toggleFlash,
              icon: Icon(
                state.torchState == TorchState.on
                    ? Icons.flash_on
                    : Icons.flash_off,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: MobileScanner(
                    controller: _cameraController,
                    onDetect: _onDetect,
                    errorBuilder: (context, error) => ColoredBox(
                      color: Theme.of(context)
                          .colorScheme
                          .surfaceContainerHighest,
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.no_photography_outlined,
                                size: 40,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                strings.text('scannerCameraError'),
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                strings.text('scannerCameraHelp'),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    overlayBuilder: (context, constraints) => IgnorePointer(
                      child: Center(
                        child: Container(
                          width: 264,
                          height: 156,
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.white, width: 3),
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _codeController,
                enabled: !_isLookingUp,
                textInputAction: TextInputAction.search,
                onSubmitted: (value) => unawaited(_lookupCode(value)),
                decoration: InputDecoration(
                  labelText: strings.text('scannerManualCode'),
                  hintText: strings.text('scannerManualHint'),
                  prefixIcon: const Icon(Icons.keyboard_alt_outlined),
                  suffixIcon: IconButton(
                    tooltip: strings.text('scannerSearch'),
                    onPressed: _isLookingUp
                        ? null
                        : () => unawaited(_lookupCode(_codeController.text)),
                    icon: const Icon(Icons.search),
                  ),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  strings.text('scannerBluetoothHelp'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 8),
              _lookupFeedback(context, strings),
            ],
          ),
        ),
      ),
    );
  }
}
