import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'widgets/transicoes.dart';

/// Cor principal do app, com uma variação para cada modo.
enum Destaque {
  roxo('Roxo', 'Purple', Color(0xFFC08AFC), Color(0xFF7C22E6)),
  azul('Azul', 'Blue', Color(0xFF8AB4FF), Color(0xFF1F5FE0)),
  turquesa('Turquesa', 'Teal', Color(0xFF5FD9CF), Color(0xFF0B7A75)),
  rosa('Rosa', 'Pink', Color(0xFFFF9ACB), Color(0xFFC2187A)),
  laranja('Laranja', 'Orange', Color(0xFFFFB169), Color(0xFFB4510A));

  const Destaque(this.nome, this.nomeIngles, this.noEscuro, this.noClaro);
  final String nome;
  final String nomeIngles;
  final Color noEscuro;
  final Color noClaro;
}

/// Paleta das telas. Use `context.cores`.
@immutable
class Cores extends ThemeExtension<Cores> {
  const Cores({
    required this.escuro,
    required this.fundo,
    required this.barra,
    required this.campo,
    required this.borda,
    required this.linha,
    required this.texto,
    required this.textoSuave,
    required this.destaque,
    required this.sobreDestaque,
    required this.destaqueSuave,
    required this.textoDestaque,
    required this.barraGrafico,
    required this.vivo,
    required this.verdeTexto,
    required this.vermelhoTexto,
    required this.verde,
    required this.rosa,
    required this.faixaVerde,
    required this.faixaRosa,
    required this.erro,
  });

  factory Cores.de(Destaque d, Brightness brilho) {
    if (brilho == Brightness.dark) {
      const fundo = Color(0xFF0D081A);
      final cor = d.noEscuro;
      Color mistura(double a) => Color.alphaBlend(cor.withValues(alpha: a), fundo);
      return Cores(
        escuro: true,
        fundo: fundo,
        barra: const Color(0xFF171126),
        campo: const Color(0xFF211934),
        borda: const Color(0xFF55496E),
        linha: const Color(0xFF342A4A),
        texto: const Color(0xFFFFFFFF),
        textoSuave: const Color(0xFFC9C1DA),
        destaque: cor,
        sobreDestaque: const Color(0xFF1A1030),
        destaqueSuave: mistura(.22),
        textoDestaque: cor,
        barraGrafico: cor,
        vivo: Color.lerp(d.noEscuro, d.noClaro, .35)!,
        verdeTexto: const Color(0xFF8DF52F),
        vermelhoTexto: const Color(0xFFFF8FB4),
        verde: const Color(0xFF9DF53A),
        rosa: const Color(0xFFFB86AD),
        faixaVerde: Colors.transparent,
        faixaRosa: const Color(0xFF41233E),
        erro: const Color(0xFFFF9BA8),
      );
    }
    final cor = d.noClaro;
    Color mistura(double a) => Color.alphaBlend(cor.withValues(alpha: a), Colors.white);
    return Cores(
      escuro: false,
      fundo: const Color(0xFFFAF6FF),
      barra: const Color(0xFFFFFFFF),
      campo: mistura(.07),
      borda: mistura(.28),
      linha: const Color(0xFFE4DFEE),
      texto: const Color(0xFF120B22),
      textoSuave: const Color(0xFF5A5270),
      destaque: cor,
      sobreDestaque: Colors.white,
      destaqueSuave: mistura(.17),
      textoDestaque: cor,
      barraGrafico: Color.alphaBlend(Colors.white.withValues(alpha: .35), cor),
      vivo: cor,
      verdeTexto: const Color(0xFF0A7407),
      vermelhoTexto: const Color(0xFFC01F55),
      verde: const Color(0xFFAEF336),
      rosa: const Color(0xFFFE7EA9),
      faixaVerde: const Color(0xFFE9F6D3),
      faixaRosa: const Color(0xFFFEDDEA),
      erro: const Color(0xFFB3203B),
    );
  }

  final bool escuro;
  final Color fundo;
  final Color barra;
  final Color campo;
  final Color borda;
  final Color linha;
  final Color texto;
  final Color textoSuave;
  final Color destaque;
  final Color sobreDestaque;
  final Color destaqueSuave;
  final Color textoDestaque;
  final Color barraGrafico;

  /// Tom forte do destaque, para ícones brancos e linhas, nos dois modos.
  final Color vivo;
  final Color verdeTexto;
  final Color vermelhoTexto;

  /// Preenchimentos: sobre eles, o texto e os ícones são sempre escuros.
  final Color verde;
  final Color rosa;
  static const sobreVivo = Color(0xFF1A1030);

  final Color faixaVerde;
  final Color faixaRosa;
  final Color erro;

  @override
  Cores copyWith() => this;

  @override
  Cores lerp(Cores? other, double t) => other == null || t < .5 ? this : other;
}

extension CoresDoContexto on BuildContext {
  Cores get cores => Theme.of(this).extension<Cores>()!;
}

ThemeData criarTema(Destaque destaque, Brightness brilho) {
  final c = Cores.de(destaque, brilho);
  final esquema = ColorScheme.fromSeed(seedColor: destaque.noClaro, brightness: brilho).copyWith(
    primary: c.destaque,
    onPrimary: c.sobreDestaque,
    surface: c.fundo,
    onSurface: c.texto,
    onSurfaceVariant: c.textoSuave,
    outline: c.borda,
    outlineVariant: c.linha,
    error: c.erro,
  );
  OutlineInputBorder contorno(Color cor, [double largura = 1]) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: BorderSide(color: cor, width: largura),
  );

  return ThemeData(
    colorScheme: esquema,
    fontFamily: 'Inter',
    fontFamilyFallback: const ['Noto Color Emoji'],
    // O Material afasta as letras pensando na Roboto; a Inter não precisa.
    textTheme: const TextTheme(
      titleMedium: TextStyle(letterSpacing: 0),
      titleSmall: TextStyle(letterSpacing: 0),
      bodyLarge: TextStyle(letterSpacing: 0),
      bodyMedium: TextStyle(letterSpacing: 0),
      bodySmall: TextStyle(letterSpacing: 0),
      labelLarge: TextStyle(letterSpacing: 0),
    ),
    scaffoldBackgroundColor: c.fundo,
    // iPhone e Mac mantêm a transição do sistema, que permite voltar arrastando.
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        ...const PageTransitionsTheme().builders,
        TargetPlatform.android: const TransicaoSuave(),
        TargetPlatform.windows: const TransicaoSuave(),
        TargetPlatform.linux: const TransicaoSuave(),
      },
    ),
    extensions: [c],
    dividerTheme: DividerThemeData(color: c.linha, thickness: 1, space: 1),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: c.campo,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: TextStyle(color: c.textoSuave, fontSize: 15),
      enabledBorder: contorno(c.borda),
      focusedBorder: contorno(c.destaque, 2),
      errorBorder: contorno(c.erro),
      focusedErrorBorder: contorno(c.erro, 2),
      errorMaxLines: 3,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 52),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.escuro ? const Color(0xFF1B142B) : Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: c.borda,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.escuro ? const Color(0xFF1B142B) : Colors.white,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.escuro ? Colors.white : const Color(0xFF1A1030),
      contentTextStyle: TextStyle(
        fontFamily: 'Inter',
        color: c.escuro ? const Color(0xFF1A1030) : Colors.white,
      ),
    ),
  );
}

/// Ícones da barra de status legíveis nos dois modos.
SystemUiOverlayStyle estiloDoSistema(Cores c) =>
    (c.escuro ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: c.fundo,
    );
