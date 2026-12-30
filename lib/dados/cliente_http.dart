/// Cliente HTTP do login. No navegador, ele deixa o próprio navegador guardar e
/// enviar o cookie de sessão; no celular, quem faz isso é a [Sessao].
library;

export 'cliente_http_app.dart' if (dart.library.js_interop) 'cliente_http_navegador.dart';
