import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../dados/pro.dart';
import '../escopo.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import '../widgets/coroa.dart';
import '../widgets/itens_opcoes.dart';
import 'escolher_plano.dart';
import 'planos.dart';

class TelaMinhaAssinatura extends StatelessWidget {
  const TelaMinhaAssinatura({super.key});

  void _abrir(BuildContext context, Widget tela) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => tela));

  Future<void> _gerenciarPagamento(BuildContext context, Assinatura a) async {
    if (a.deTeste) {
      return informar(
        context,
        context.t('Assinatura de teste', 'Test subscription'),
        context.t(
          'Ela foi ativada sem pagamento, então não há cartão para gerenciar.',
          'It was activated without payment, so there is no card to manage.',
        ),
      );
    }
    if (a.porPix) {
      return informar(
        context,
        context.t('Pago com Pix', 'Paid with Pix'),
        context.t(
          'Cada Pix vale por um período e não renova sozinho. Para continuar depois, é só pagar '
              'de novo em "Renovar com Pix". Os dias que faltam são somados.',
          'Each Pix covers one period and does not renew by itself. To continue, just pay again in '
              '"Renew with Pix". The remaining days are added.',
        ),
      );
    }
    await abrirLink(context, Uri.parse(assinaturasGooglePlay));
  }

  Future<void> _restaurar(BuildContext context) async {
    try {
      await context.repositorio.recarregar();
      if (!context.mounted) return;
      avisar(
        context,
        context.repositorio.assinatura == null
            ? context.t('Nenhuma assinatura encontrada.', 'No subscription found.')
            : context.t('Assinatura atualizada.', 'Subscription refreshed.'),
      );
    } catch (erro) {
      if (context.mounted) avisar(context, explicarErro(context, erro));
    }
  }

  Future<void> _cancelar(BuildContext context, Assinatura a) async {
    if (!a.deTeste) return abrirLink(context, Uri.parse(assinaturasGooglePlay));
    final data = context.formatos.dataCompleta(a.validaAte);
    final confirmou = await confirmar(
      context,
      titulo: context.t('Cancelar assinatura?', 'Cancel subscription?'),
      texto: context.t(
        'Você continua com o PRO até $data. Depois, quem você convidou perde o acesso '
            'à sua carteira. Seus lançamentos continuam salvos.',
        'You keep PRO until $data. After that, people you invited lose access to your '
            'wallet. Your entries stay saved.',
      ),
      acao: context.t('Cancelar assinatura', 'Cancel subscription'),
      voltar: context.t('Manter', 'Keep'),
    );
    if (!confirmou || !context.mounted) return;
    try {
      await context.repositorio.cancelarAssinatura();
    } catch (erro) {
      if (context.mounted) avisar(context, explicarErro(context, erro));
    }
  }

  Future<void> _suporte(BuildContext context) => emailSuporte.isEmpty
      ? informar(
          context,
          context.t('Suporte em breve', 'Support coming soon'),
          context.t(
            'O canal de atendimento ainda está sendo definido.',
            'The support channel is still being set up.',
          ),
        )
      : abrirLink(context, Uri(scheme: 'mailto', path: emailSuporte));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: Cabecalho(titulo: context.t('Minha assinatura', 'My subscription')),
    body: Coluna(
      child: ListenableBuilder(
        listenable: context.repositorio,
        builder: (context, _) {
          final a = context.repositorio.assinatura;
          if (a == null) {
            return Recado(
              icone: Icons.workspace_premium_outlined,
              texto: context.t(
                'Você está no plano Gratuito.',
                'You are on the Free plan.',
              ),
              botao: context.t('Conhecer o PRO', 'See PRO'),
              aoTocar: () => _abrir(context, const TelaPlanos()),
            );
          }
          return _conteudo(context, a);
        },
      ),
    ),
  );

  Widget _conteudo(BuildContext context, Assinatura a) {
    final c = context.cores;
    return ListView(
      padding: const EdgeInsets.fromLTRB(margem, 8, margem, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.only(bottom: 14),
          decoration: BoxDecoration(
            color: c.destaqueSuave,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Row(
            children: [
              ExcludeSemantics(
                child: CircleAvatar(
                  radius: 25,
                  backgroundColor: c.destaque,
                  child: Coroa(cor: c.sobreDestaque, tamanho: 30),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      nomeDoPlano(context, a.planoId),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      validadeDaAssinatura(context, a),
                      style: const TextStyle(fontSize: 13),
                    ),
                    if (a.deTeste)
                      Text(
                        a.permanente
                            ? context.t('Sem cobrança', 'Not charged')
                            : context.t('Teste, sem cobrança', 'Test, not charged'),
                        style: TextStyle(fontSize: 13, color: c.textoSuave),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                decoration: ShapeDecoration(
                  color: a.cancelada ? const Color(0xFF6B6478) : const Color(0xFF0A7F08),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  a.cancelada
                      ? context.t('Cancelada', 'Canceled')
                      : context.t('Ativo', 'Active'),
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
        ItemOpcao(
          icone: Icons.edit_square,
          nome: a.porPix
              ? context.t('Renovar com Pix', 'Renew with Pix')
              : context.t('Alterar plano', 'Change plan'),
          aoTocar: () => _abrir(context, const TelaEscolherPlano()),
        ),
        ItemOpcao(
          icone: Icons.credit_card_rounded,
          nome: context.t('Gerenciar pagamento', 'Manage payment'),
          aoTocar: () => _gerenciarPagamento(context, a),
        ),
        ItemOpcao(
          icone: Icons.receipt_long_outlined,
          nome: context.t('Histórico de cobranças', 'Billing history'),
          aoTocar: () => _abrir(context, const TelaCobrancas()),
        ),
        ItemOpcao(
          icone: Icons.sync_rounded,
          nome: context.t('Restaurar compra', 'Restore purchase'),
          aoTocar: () => _restaurar(context),
          ultimo: true,
        ),
        if (!a.cancelada && !a.permanente && !a.porPix)
          ItemOpcao(
            estilo: EstiloItem.perigo,
            icone: Icons.close_rounded,
            nome: context.t('Cancelar assinatura', 'Cancel subscription'),
            aoTocar: () => _cancelar(context, a),
          ),
        const SizedBox(height: 14),
        ItemOpcao(
          estilo: EstiloItem.cartao,
          icone: Icons.help_outline_rounded,
          nome: context.t('Dúvidas?', 'Questions?'),
          detalhe: context.t('Fale com o suporte.', 'Contact support.'),
          aoTocar: () => _suporte(context),
        ),
      ],
    );
  }
}

class TelaCobrancas extends StatelessWidget {
  const TelaCobrancas({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: Cabecalho(titulo: context.t('Histórico de cobranças', 'Billing history')),
    body: Coluna(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
        children: [
          Carregador<List<Cobranca>>(
            chave: 0,
            buscar: context.repositorio.cobrancas,
            construir: (context, cobrancas) {
              if (cobrancas.isEmpty) {
                return Recado(
                  icone: Icons.receipt_long_outlined,
                  texto: context.t('Nenhuma cobrança até agora.', 'No charges so far.'),
                );
              }
              final f = context.formatos;
              return Column(
                children: [
                  for (final cobranca in cobrancas)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        nomeDoPlano(context, cobranca.planoId),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${f.dataCompleta(cobranca.quando)} • ${switch (cobranca.situacao) {
                          SituacaoCobranca.paga => context.t('Paga', 'Paid'),
                          SituacaoCobranca.estornada => context.t('Estornada', 'Refunded'),
                          SituacaoCobranca.falhou => context.t('Não aprovada', 'Declined'),
                        }}',
                      ),
                      trailing: Text(
                        f.reais(cobranca.centavos),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}

Future<void> abrirLink(BuildContext context, Uri uri) async {
  var abriu = false;
  try {
    abriu = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    // Sem app para abrir: o aviso abaixo explica.
  }
  if (!abriu && context.mounted) {
    avisar(
      context,
      context.t('Não foi possível abrir neste aparelho.', 'Could not open it on this device.'),
    );
  }
}
