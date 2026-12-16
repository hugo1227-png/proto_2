import 'package:http/browser_client.dart';

BrowserClient sessionHttpClient() => BrowserClient()..withCredentials = true;
