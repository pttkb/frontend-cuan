import 'package:flutter/widgets.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

/// WebView palsu, supaya halaman chart layar penuh bisa dites: pasang sebagai
/// `InAppWebViewPlatform.instance`. Halamannya langsung selesai dimuat; perintah yang dikirim app
/// tidak dijalankan, hanya dicatat di [scripts].
class FakeWebViewPlatform extends InAppWebViewPlatform {
  final List<String> scripts = <String>[];

  @override
  PlatformInAppWebViewWidget createPlatformInAppWebViewWidget(
    PlatformInAppWebViewWidgetCreationParams params,
  ) => _FakeWebView(params, scripts);
}

class _FakeWebView extends PlatformInAppWebViewWidget {
  _FakeWebView(super.params, this.scripts) : super.implementation();

  final List<String> scripts;

  @override
  Widget build(BuildContext context) => _Page(params, scripts);

  @override
  T controllerFromPlatform<T>(PlatformInAppWebViewController controller) =>
      throw UnimplementedError();

  @override
  void dispose() {}
}

class _Page extends StatefulWidget {
  const _Page(this.params, this.scripts);

  final PlatformInAppWebViewWidgetCreationParams params;
  final List<String> scripts;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> {
  @override
  void initState() {
    super.initState();
    final PlatformInAppWebViewWidgetCreationParams params = widget.params;
    final dynamic controller = params.controllerFromPlatform!(_Controller(widget.scripts));
    params.onWebViewCreated?.call(controller);
    params.onLoadStop?.call(controller, null);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

class _Controller extends PlatformInAppWebViewController {
  _Controller(this.scripts)
    : super.implementation(const PlatformInAppWebViewControllerCreationParams(id: 0));

  final List<String> scripts;

  @override
  void addJavaScriptHandler({
    required String handlerName,
    required JavaScriptHandlerCallback callback,
  }) {}

  @override
  Future<dynamic> evaluateJavascript({
    required String source,
    ContentWorld? contentWorld,
  }) async {
    scripts.add(source);
    return source.startsWith('typeof '); // "halaman siap dan belum diisi?" -> ya
  }
}
