import 'gundua_api_client.dart';

/// Maps technical failures to user-facing guidance. Unknown server text and
/// exception details remain out of the interface, even for 4xx responses.
abstract final class UserMessage {
  static const _safe = <String>{
    'Indica um nome válido.',
    'Indica um email válido.',
    'A palavra-passe deve ter entre 8 e 200 caracteres.',
    'Este email já está registado.',
    'Email inválido.',
    'Palavra-passe atual incorreta.',
    'Código inválido ou expirado.',
    'Confirma a palavra-passe e escreve ELIMINAR.',
    'Nome de utilizador inválido (3–24 caracteres).',
    'Conteúdo não encontrado.',
    'Publicação não encontrada.',
    'Utilizador não encontrado.',
    'Este pedido mudou. Atualiza a lista.',
    'Já recebeste um pedido. Aceita-o ou recusa-o.',
    'Não tens um pedido recebido deste utilizador.',
    'Não podes seguir a tua própria conta.',
    'Demasiados pedidos. Tenta mais tarde.',
    'Interação indisponível.',
    'Denúncia inválida.',
    'Email ou palavra-passe inválidos.',
    'Nome de utilizador indisponível.',
    'Nome obrigatório.',
    'Já existe uma conta guardada.',
    'Não foi possível guardar a conta neste dispositivo.',
    'Não foi possível guardar o perfil.',
    'Confirma o título, a descrição e a fotografia da experiência.',
    'Avaliação inválida (1–5 estrelas e comentário até 600 caracteres).',
    'Preenche os dados do lugar corretamente.',
    'Confirma a localização do lugar.',
    'Fotografia inválida ou demasiado grande.',
    'Indicação de preço inválida.',
    'Tipo de espaço inválido.',
    'Já existe um lugar com este nome e localização.',
    'Escolhe uma imagem JPEG, PNG ou WebP até 900 KB.',
    'Formato de fotografia inválido.',
    'Seleciona até quatro fotografias válidas (700 KB cada).',
    'Seleciona até dez amigos.',
    'Só podes identificar pessoas que segues.',
    'Apenas o autor pode editar.',
    'Só o proprietário pode gerir esta coleção.',
    'Experiência não encontrada.',
    'Comentário não encontrado.',
    'Coleção não encontrada.',
    'Local não encontrado.',
    'Morada não encontrada. Podes usar o GPS no local.',
    'Os serviços de localização estão desligados. Activa-os nas definições.',
    'A permissão foi bloqueada. Autoriza a localização nas definições do dispositivo.',
    'Sem permissão de localização. Escolhe uma cidade.',
    'Sem sinal de GPS. Tenta de novo ou seleciona uma cidade.',
    'A localização está desactivada nas definições do dispositivo.',
    'Não foi possível guardar a localização.',
    'Histórico de categorias eliminado.',
    'Localização guardada eliminada.',
  };

  static String error(
    Object? error, {
    String fallback = 'Não foi possível concluir o pedido. Tenta novamente.',
  }) {
    if (error is GunduaConnectionException) {
      return switch (error.kind) {
        ConnectionFailure.network =>
          'Verifica a ligação à internet e tenta novamente.',
        ConnectionFailure.timeout =>
          'O pedido demorou demasiado. Tenta novamente.',
        ConnectionFailure.sessionChanged =>
          'A tua sessão mudou. Volta a abrir esta página.',
        ConnectionFailure.localStorage =>
          'Não foi possível guardar neste dispositivo. Tenta novamente.',
        _ => fallback,
      };
    }
    if (error is GunduaApiException) {
      final code = error.statusCode;
      if (code >= 500) return fallback;
      if (code == 429) return 'Demasiadas tentativas. Tenta mais tarde.';
      if (_safe.contains(error.message)) return error.message;
      return switch (code) {
        400 || 422 => 'Confirma os dados que preencheste e tenta novamente.',
        401 => 'Inicia sessão novamente para continuar.',
        403 => 'Não tens permissão para realizar esta ação.',
        404 => 'Este conteúdo já não está disponível.',
        409 => 'Não foi possível guardar esta alteração. Verifica os dados e tenta novamente.',
        413 => 'O ficheiro é demasiado grande. Escolhe um mais pequeno.',
        _ => fallback,
      };
    }
    // Only exact, known messages from local validation may be surfaced.
    final text = error is StateError
        ? error.message.toString()
        : error is String
        ? error
        : error is Exception
        ? error.toString().replaceFirst('Exception: ', '')
        : '';
    if (_safe.contains(text)) return text;
    if (text ==
        'Sem acesso à localização. Dá permissão no navegador ou escolhe uma cidade..') {
      return 'Autoriza a localização nas definições ou escolhe uma cidade.';
    }
    if (text.startsWith(
      'Não foi possível aceder ao GPS. Muda para uma ligação segura (HTTPS)',
    )) {
      return 'Não foi possível usar a localização. Escolhe uma cidade.';
    }
    return fallback;
  }
}
