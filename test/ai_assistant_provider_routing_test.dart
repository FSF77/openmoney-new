import 'package:flutter_test/flutter_test.dart';
import 'package:openmoney/services/ai_assistant_service.dart';

void main() {
  group('AIAssistantService — Roteamento e Payloads de Provedores', () {
    test('candidateModelsFor usa slugs atualizados e remove modelos descontinuados', () {
      final geminiModels =
          AIAssistantService.candidateModelsFor(AIProviderType.gemini);
      expect(geminiModels, contains('gemini-2.5-flash-lite'));
      expect(geminiModels, contains('gemini-2.5-flash'));
      expect(geminiModels, isNot(contains('gemini-2.0-flash')));
      expect(geminiModels, isNot(contains('gemini-1.5-flash')));

      final openRouterModels =
          AIAssistantService.candidateModelsFor(AIProviderType.openrouter);
      expect(openRouterModels, contains('google/gemini-2.5-flash-lite'));
      expect(openRouterModels, contains('openrouter/free'));
      expect(
        openRouterModels,
        isNot(contains('mistralai/mistral-small-24b-instruct-2501:free')),
      );
      expect(
        openRouterModels,
        isNot(contains('google/gemini-2.0-flash-exp:free')),
      );

      final withPreferred = AIAssistantService.candidateModelsFor(
        AIProviderType.openrouter,
        preferredModel: 'openrouter/free',
      );
      expect(withPreferred.first, 'openrouter/free');
      expect(
        withPreferred.where((m) => m == 'openrouter/free').length,
        1,
      );
    });

    test('buildOpenRouterPayload adapta content e omite response_format em modelos gratuitos', () {
      final freePayload = AIAssistantService.buildOpenRouterPayload(
        model: 'openrouter/free',
        systemPrompt: 'Sistema',
        userPrompt: 'Olá',
      );
      expect(freePayload.containsKey('response_format'), isFalse);
      final freeMessages = freePayload['messages'] as List<dynamic>;
      expect(freeMessages[1]['content'], 'Olá');

      final freeTagPayload = AIAssistantService.buildOpenRouterPayload(
        model: 'meta-llama/llama-3.3-70b-instruct:free',
        systemPrompt: 'Sistema',
        userPrompt: 'Olá',
      );
      expect(freeTagPayload.containsKey('response_format'), isFalse);

      final paidTextPayload = AIAssistantService.buildOpenRouterPayload(
        model: 'google/gemini-2.5-flash-lite',
        systemPrompt: 'Sistema',
        userPrompt: 'Olá',
      );
      expect(paidTextPayload['max_tokens'], 2048);
      expect(paidTextPayload['response_format'], {'type': 'json_object'});
      expect((paidTextPayload['messages'] as List<dynamic>)[1]['content'], 'Olá');

      final paidImagePayload = AIAssistantService.buildOpenRouterPayload(
        model: 'google/gemini-2.5-flash-lite',
        systemPrompt: 'Sistema',
        userPrompt: 'Analise',
        attachmentBase64: 'YWJj',
        attachmentMimeType: 'image/png',
      );
      final imageContent =
          (paidImagePayload['messages'] as List<dynamic>)[1]['content'];
      expect(imageContent, isA<List<dynamic>>());
      expect((imageContent as List<dynamic>).length, 2);
      expect(imageContent[1]['type'], 'image_url');
    });

    test('isFatalAuthError identifica apenas falhas reais de autenticação', () {
      expect(AIAssistantService.isFatalAuthError(401, 'Unauthorized'), isTrue);
      expect(AIAssistantService.isFatalAuthError(403, 'Forbidden'), isTrue);
      expect(
        AIAssistantService.isFatalAuthError(400, 'API_KEY_INVALID: bad key'),
        isTrue,
      );
      expect(AIAssistantService.isFatalAuthError(503, 'High demand'), isFalse);
      expect(AIAssistantService.isFatalAuthError(429, 'Rate limit'), isFalse);
      expect(AIAssistantService.isFatalAuthError(404, 'Not found'), isFalse);
    });

    test('testProviderConnection em modo Nuvem Cloud sem login retorna erro claro imediato', () async {
      final result = await AIAssistantService.instance.testProviderConnection(
        provider: AIProviderType.openrouter,
        apiKey: '',
        useCloudManaged: true,
      );
      expect(result.ok, isFalse);
      expect(result.message, contains('OpenMoney Cloud'));
    });

    test('formatCloudError formata HTTP 504 do Cloudflare sem expor JSON bruto', () {
      const raw504 =
          '{"title":"Error 504: Gateway time-out","status":504,"cloudflare_error":true}';
      final formatted = AIAssistantService.formatCloudError(504, raw504);
      expect(formatted, contains('Tempo limite excedido'));
      expect(formatted, contains('HTTP 504'));
      expect(formatted, isNot(contains('cloudflare_error')));
    });
  });
}
