import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:proto_2/services/gundua_api_client.dart';
import 'package:proto_2/services/user_message.dart';
import 'package:proto_2/theme/gundua_theme.dart';
import 'package:proto_2/widgets/content_state.dart';

void main() {
  test('Error guidance does not expose implementation details', () {
    const forbidden = ['Cloud Vision', 'SELECT', 'HTTP', 'MySQL', 'API'];
    final messages = [
      UserMessage.error(const GunduaApiException(400, 'SELECT * FROM users')),
      UserMessage.error(
        const GunduaApiException(
          403,
          'Origem não autorizada. Configura ALLOWED_ORIGINS.',
        ),
      ),
      UserMessage.error(
        const GunduaApiException(503, 'Cloud Vision API não configurada'),
      ),
      UserMessage.error(StateError('MySQL: internal error')),
      UserMessage.error(
        const GunduaConnectionException(ConnectionFailure.configuration),
      ),
    ];
    for (final message in messages) {
      for (final token in forbidden) {
        expect(message, isNot(contains(token)));
      }
    }
  });

  test('Actionable account validation and retry guidance are preserved', () {
    expect(
      UserMessage.error(
        const GunduaApiException(409, 'Este email já está registado.'),
      ),
      'Este email já está registado.',
    );
    expect(
      UserMessage.error(const GunduaApiException(429, 'internal quota')),
      'Demasiadas tentativas. Tenta mais tarde.',
    );
    expect(
      UserMessage.error(const GunduaApiException(401, 'invalid session')),
      'Inicia sessão novamente para continuar.',
    );
  });

  test(
    'Theme keeps numerical alignment and readable secondary/control contrast',
    () {
      final theme = GunduaTheme.light();
      expect(
        theme.textTheme.bodyMedium!.fontFeatures,
        contains(const FontFeature.tabularFigures()),
      );
      double contrast(Color a, Color b) {
        final x = a.computeLuminance(), y = b.computeLuminance();
        return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
      }

      expect(
        contrast(GunduaTheme.muted, GunduaTheme.surface),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        contrast(GunduaTheme.controlLine, GunduaTheme.surface),
        greaterThanOrEqualTo(3),
      );
    },
  );

  testWidgets('Skeleton fits a narrow screen without fake content', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: GunduaTheme.light(),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: ContentSkeleton(rows: 2, media: true),
          ),
        ),
      ),
    );
    expect(find.byType(ContentSkeleton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Retry control calls the owning action', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: GunduaTheme.light(),
        home: Scaffold(
          body: ContentRetry(
            message: 'Não foi possível carregar.',
            onRetry: () => calls++,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Tentar novamente'));
    expect(calls, 1);
  });
}
