import 'package:material_ui/material_ui.dart';

import '../escopo.dart';
import '../formatos.dart';
import '../preferencias.dart';
import '../tema.dart';
import '../widgets/comuns.dart';
import 'categorias.dart';
import 'transferencias.dart';

class TelaOpcoes extends StatelessWidget {
  const TelaOpcoes({super.key});

  void _abrir(BuildContext context, Widget tela) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => tela));

  @override
  Widget build(BuildContext context) {
    final p = context.preferencias;
    final temas = {
      ThemeMode.dark: context.t('Escuro', 'Dark'),
      ThemeMode.light: context.t('Claro', 'Light'),
      ThemeMode.system: context.t('Igual ao do aparelho', 'Same as device'),
    };

    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Opções', 'Options')),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
          children: [
            _Secao(context.t('Configurações básicas', 'Basic settings')),
            _Item(
              icone: Icons.edit_note_rounded,
              nome: context.t('Editar categorias', 'Edit categories'),
              aoTocar: () => _abrir(context, const TelaCategorias()),
            ),
            _Item(
              marca: p.moeda.simbolo,
              nome: context.t('Formato de moeda', 'Currency format'),
              aoTocar: () async {
                final nova = await escolherOpcao<Moeda>(
                  context,
                  titulo: context.t('Formato de moeda', 'Currency format'),
                  atual: p.moeda,
                  opcoes: {
                    Moeda.real: context.t('Real: R\$ 1.234,56', 'Real: R\$ 1.234,56'),
                    Moeda.dolar: context.t('Dólar: US\$ 1,234.56', 'Dollar: US\$ 1,234.56'),
                    Moeda.euro: 'Euro: € 1.234,56',
                  },
                );
                if (nova != null) p.moeda = nova;
              },
            ),
            _Item(
              icone: Icons.calendar_today_outlined,
              nome: context.t('Formato de data e hora', 'Date and time format'),
              aoTocar: () => _abrir(context, const TelaDataHora()),
            ),
            _Item(
              icone: Icons.swap_horiz_rounded,
              nome: context.t('Transferências', 'Transfers'),
              aoTocar: () => _abrir(context, const TelaTransferencias()),
            ),
            _Secao(context.t('Aparência', 'Appearance')),
            _Item(
              icone: p.tema == ThemeMode.light
                  ? Icons.light_mode_outlined
                  : Icons.dark_mode_outlined,
              nome: context.t('Tema', 'Theme'),
              detalhe: temas[p.tema],
              aoTocar: () async {
                final novo = await escolherOpcao<ThemeMode>(
                  context,
                  titulo: context.t('Tema', 'Theme'),
                  atual: p.tema,
                  opcoes: temas,
                );
                if (novo != null) p.tema = novo;
              },
            ),
            _Item(
              icone: Icons.palette_outlined,
              nome: context.t('Alterar cores', 'Change colors'),
              detalhe: context.t(p.destaque.nome, p.destaque.nomeIngles),
              aoTocar: () async {
                final escuro = context.cores.escuro;
                final nova = await escolherOpcao<Destaque>(
                  context,
                  titulo: context.t('Cor do app', 'App color'),
                  atual: p.destaque,
                  opcoes: {for (final d in Destaque.values) d: context.t(d.nome, d.nomeIngles)},
                  marca: (d) =>
                      CircleAvatar(radius: 14, backgroundColor: escuro ? d.noEscuro : d.noClaro),
                );
                if (nova != null) p.destaque = nova;
              },
            ),
            _Item(
              icone: Icons.language_rounded,
              nome: context.t('Idioma', 'Language'),
              detalhe: p.idioma.nome,
              aoTocar: () async {
                final novo = await escolherOpcao<Idioma>(
                  context,
                  titulo: context.t('Idioma', 'Language'),
                  atual: p.idioma,
                  opcoes: {for (final i in Idioma.values) i: i.nome},
                );
                if (novo != null) p.idioma = novo;
              },
            ),
            _Item(
              icone: Icons.notifications_none_rounded,
              nome: context.t('Notificações', 'Notifications'),
              aoTocar: () => _abrir(context, const TelaNotificacoes()),
            ),
            _Secao(context.t('Conta', 'Account')),
            _Item(
              icone: Icons.logout_rounded,
              nome: context.t('Sair', 'Sign out'),
              detalhe: context.sessao.email,
              aoTocar: () => _sair(context),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _sair(BuildContext context) async {
    final sessao = context.sessao;
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('Sair da conta?', 'Sign out?')),
        content: Text(
          context.t(
            'Seus lançamentos continuam salvos. É só entrar de novo.',
            'Your entries stay saved. Just sign in again.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.t('Cancelar', 'Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.t('Sair', 'Sign out')),
          ),
        ],
      ),
    );
    if (confirmou ?? false) await sessao.sair();
  }
}

class _Secao extends StatelessWidget {
  const _Secao(this.texto);
  final String texto;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(
      texto,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: context.cores.textoDestaque,
      ),
    ),
  );
}

class _Item extends StatelessWidget {
  const _Item({this.icone, this.marca, required this.nome, required this.aoTocar, this.detalhe});

  final IconData? icone;
  final String? marca;
  final String nome;
  final String? detalhe;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final c = context.cores;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: c.linha)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 4),
        minTileHeight: 54,
        leading: SizedBox(
          width: 32,
          child: marca != null
              ? Text(
                  marca!,
                  textAlign: TextAlign.center,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontSize: marca!.length > 2 ? 13 : 17,
                    fontWeight: FontWeight.w600,
                    color: c.texto,
                  ),
                )
              : Icon(icone, color: c.texto),
        ),
        title: Text(nome, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
        subtitle: detalhe == null
            ? null
            : Text(detalhe!, style: TextStyle(fontSize: 13, color: c.textoSuave)),
        trailing: Icon(Icons.chevron_right_rounded, color: c.texto),
        onTap: aoTocar,
      ),
    );
  }
}

class TelaDataHora extends StatelessWidget {
  const TelaDataHora({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.preferencias;
    final agora = context.agora;
    final f = context.formatos;
    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Data e hora', 'Date and time')),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
          children: [
            _Secao(context.t('Data', 'Date')),
            RadioGroup<FormatoData>(
              groupValue: p.formatoData,
              onChanged: (v) {
                if (v != null) p.formatoData = v;
              },
              child: Column(
                children: [
                  for (final formato in FormatoData.values)
                    RadioListTile<FormatoData>(
                      value: formato,
                      contentPadding: EdgeInsets.zero,
                      title: Text(_exemplo(f, formato, agora)),
                    ),
                ],
              ),
            ),
            _Secao(context.t('Hora', 'Time')),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.t('Relógio de 24 horas', '24-hour clock')),
              subtitle: Text(f.hora(agora)),
              value: p.relogio24h,
              onChanged: (v) => p.relogio24h = v,
            ),
          ],
        ),
      ),
    );
  }

  static String _exemplo(Formatos f, FormatoData formato, DateTime agora) => Formatos(
    idioma: f.idioma,
    moeda: f.moeda,
    data: formato,
    relogio24h: f.relogio24h,
  ).dataCompleta(agora);
}

class TelaNotificacoes extends StatelessWidget {
  const TelaNotificacoes({super.key});

  @override
  Widget build(BuildContext context) {
    final p = context.preferencias;
    return Scaffold(
      appBar: Cabecalho(titulo: context.t('Notificações', 'Notifications')),
      body: Coluna(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(margem, 4, margem, 24),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                context.t(
                  'Os avisos aparecem no sino da tela Início.',
                  'Alerts show up on the bell in the Home screen.',
                ),
                style: TextStyle(color: context.cores.textoSuave),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.t('Gastos altos no mês', 'High spending this month')),
              subtitle: Text(
                context.t(
                  'Quando as despesas passam de 80% das receitas',
                  'When expenses go over 80% of income',
                ),
              ),
              value: p.avisarGastos,
              onChanged: (v) => p.avisarGastos = v,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(context.t('Dias sem lançar', 'Days without entries')),
              subtitle: Text(
                context.t(
                  'Quando você fica 3 dias sem registrar nada',
                  'When you go 3 days without adding anything',
                ),
              ),
              value: p.avisarSemLancamentos,
              onChanged: (v) => p.avisarSemLancamentos = v,
            ),
          ],
        ),
      ),
    );
  }
}
