import 'package:http/browser_client.dart';
import 'package:http/http.dart' as http;

http.Client criarClienteDoLogin() => BrowserClient()..withCredentials = true;
