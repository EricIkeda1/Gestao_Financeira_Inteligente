import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestao_financeira_inteligente/dados/erros.dart';
import 'package:gestao_financeira_inteligente/dados/modelos.dart';
import 'package:gestao_financeira_inteligente/dados/pro.dart';
import 'package:gestao_financeira_inteligente/dados/repositorio.dart';
import 'package:gestao_financeira_inteligente/dados/sessao.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'apoio.dart';

const _cookie = '__Secure-neon-auth.session_token=abc.def%3D';
final _daquiAPouco = DateTime.now().add(const Duration(minutes: 15));

http.Response _json(Object? corpo, [int status = 200, Map<String, String> cabecalhos = const {}]) =>
    http.Response(
      jsonEncode(corpo),
      status,
      headers: {'content-type': 'application/json; charset=utf-8', ...cabecalhos},
    );

Matcher _falha(Falha f) => throwsA(isA<ErroApp>().having((e) => e.falha, 'falha', f));

void main() {
  group('Sessao', () {
    test('entra, guarda só o cookie de sessão e pede o JWT', () async {
      final cofre = CofreFalso();
      final pedidos = <http.Request>[];
      final sessao = Sessao(
        url: 'https://auth',
        cofre: cofre,
        cliente: MockClient((r) async {
          pedidos.add(r);
          if (r.url.path == '/sign-in/email') {
            return _json(
              {
                'user': {'name': 'Eric Ikeda', 'email': 'eric@exemplo.com'},
              },
              200,
              {
                'set-cookie':
                    'outro=1; Path=/,$_cookie; Path=/; Expires=Wed, 01 Jan 2027 00:00:00 GMT',
              },
            );
          }
          return _json({'user': <String, Object>{}}, 200, {'set-auth-jwt': jwtFalso(_daquiAPouco)});
        }),
      );
      await sessao.iniciar();
      expect(sessao.estado, EstadoSessao.fora);

      await sessao.entrar(' eric@exemplo.com ', 'segredo123');
      expect(sessao.estado, EstadoSessao.dentro);
      expect(sessao.primeiroNome, 'Eric');
      expect(cofre.valor, isNot(contains('segredo123')));
      expect(jsonDecode(pedidos.first.body), containsPair('email', 'eric@exemplo.com'));
      expect(pedidos.first.headers['Origin'], 'https://localhost');

      // Duas chamadas simultâneas usam uma única renovação.
      await Future.wait([sessao.token(), sessao.token()]);
      await sessao.token();
      expect(pedidos, hasLength(2));
      expect(pedidos.last.headers['Cookie'], _cookie);
    });

    group('Google', () {
      const desafio = '__Secure-neon-auth.session_challange=xyz';
      late CofreFalso cofre;
      late GoogleFalso google;
      late List<http.Request> pedidos;
      late http.Response troca;
      Sessao criar() => Sessao(
        url: 'https://auth',
        cofre: cofre,
        google: google,
        cliente: MockClient((r) async {
          // Fora do ar: sobra a aba.
          if (r.url.path == '/google') return _json({'code': 'BANCO'}, 500);
          pedidos.add(r);
          return switch (r.url.path) {
            '/sign-in/social' => _json(
              {'url': 'https://accounts.google.com/x', 'redirect': true},
              200,
              {'set-cookie': 'outro=1; Path=/,$desafio; Path=/; HttpOnly'},
            ),
            '/get-session' => troca,
            _ => _json({'success': true}),
          };
        }),
      );
      Uri volta(String consulta) =>
          Uri.parse('https://gestaofinanceirainteligente.vercel.app/entrar?$consulta');

      setUp(() {
        cofre = CofreFalso();
        google = GoogleFalso();
        pedidos = [];
        troca = _json(
          {
            'session': {'id': 's'},
            'user': {'name': 'Eric', 'email': 'e@gmail.com', 'emailVerified': true},
          },
          200,
          {'set-cookie': '$_cookie; Path=/'},
        );
      });

      /// O serviço de entrada e o login, com o que cada um responde.
      Sessao comServico(http.Response Function() servico, {http.Response Function()? login}) =>
          Sessao(
            url: 'https://auth',
            urlDeEntrada: 'https://entrar',
            cofre: cofre,
            google: google,
            cliente: MockClient((r) async {
              pedidos.add(r);
              return switch ('${r.url}') {
                'https://entrar/google' => servico(),
                'https://auth/sign-in/email-otp' =>
                  login?.call() ??
                      _json(
                        {
                          'user': {'name': 'Eric', 'email': 'e@gmail.com', 'emailVerified': true},
                        },
                        200,
                        {'set-cookie': '$_cookie; Path=/'},
                      ),
                'https://auth/sign-in/social' => _json(
                  {'url': 'https://accounts.google.com/x'},
                  200,
                  {'set-cookie': '$desafio; Path=/'},
                ),
                _ => throw StateError('${r.url}'),
              };
            }),
          );
      http.Response entrada({bool perdeSenha = false}) => _json({
        'email': 'e@gmail.com',
        'codigo': 'codigo-unico',
        'perde_senha': perdeSenha,
        'nome': 'Eric',
        'foto': null,
      });

      test('a janela do Android entra direto, e fechar não faz nada', () async {
        final sessao = comServico(entrada);
        google.comprovante = null;
        await sessao.comecarGoogle();
        expect(pedidos, isEmpty);
        google.comprovante = 'abc';
        await sessao.comecarGoogle();
        expect(jsonDecode(pedidos.first.body), {'comprovante': 'abc'});
        expect(jsonDecode(pedidos.last.body), {
          'email': 'e@gmail.com',
          'otp': 'codigo-unico',
          'name': 'Eric',
        });
        expect(google.abertos, isEmpty);
        expect((sessao.estado, sessao.comGoogle), (EstadoSessao.dentro, true));
        expect((sessao.motivoDaAba, sessao.senhaRemovida), ('', false));
        expect(cofre.valor, isNot(contains('codigo-unico')));
      });

      test('avisa quando a senha antiga deixou de valer', () async {
        final sessao = comServico(() => entrada(perdeSenha: true));
        await sessao.comecarGoogle();
        expect(sessao.senhaRemovida, isTrue);
      });

      test('sem a janela, pede a aba e lembra o motivo', () async {
        final sessao = criar();
        google.semJanela = true;
        await sessao.comecarGoogle();
        expect((google.abertos.length, sessao.motivoDaAba), (1, 'janela x'));
        google.volta = volta('neon_auth_session_verifier=abc');
        expect(await sessao.terminarGoogle(), isTrue);
        expect(jsonDecode(cofre.valor!), containsPair('motivo', 'janela x'));
      });

      test('com o serviço ou o código recusados, abre a aba com a mesma conta', () async {
        google.comprovante = 'a.${base64Url.encode(utf8.encode('{"email":"e@gmail.com"}'))}.c';
        for (final (servico, login, motivo) in [
          (() => _json({'code': 'BANCO'}, 500), null, 'entrar 500 BANCO'),
          (() => throw http.ClientException('fora'), null, 'fora'),
          (
            entrada,
            () => _json({'code': 'INVALID_OTP'}, 400),
            '/sign-in/email-otp 400 INVALID_OTP',
          ),
        ]) {
          google.abertos.clear();
          final sessao = comServico(servico, login: login);
          await sessao.comecarGoogle();
          expect(jsonDecode(pedidos.last.body), containsPair('loginHint', 'e@gmail.com'));
          expect(sessao.motivoDaAba, motivo);
          expect(google.abertos, hasLength(1));
        }
      });

      test('abre a aba e termina o login quando ela volta', () async {
        var sessao = criar();
        await sessao.iniciar();
        google.volta = volta('neon_auth_session_verifier=falso');
        expect(await sessao.terminarGoogle(), isFalse);
        expect(pedidos, isEmpty);

        await sessao.comecarGoogle();
        expect(google.abertos.single.host, 'accounts.google.com');
        expect(
          jsonDecode(pedidos.single.body),
          containsPair('callbackURL', 'https://gestaofinanceirainteligente.vercel.app/entrar'),
        );

        // O Android fechou o app enquanto a pessoa estava no navegador.
        sessao = criar();
        await sessao.iniciar();
        expect(sessao.estado, EstadoSessao.fora);
        google.volta = null;
        expect(await sessao.terminarGoogle(), isFalse);
        google.volta = volta('neon_auth_session_verifier=abc');
        expect(await sessao.terminarGoogle(), isTrue);
        expect(pedidos.last.url.queryParameters, {'neon_auth_session_verifier': 'abc'});
        expect(pedidos.last.headers['Cookie'], desafio);
        expect((sessao.estado, sessao.comGoogle), (EstadoSessao.dentro, true));
        expect(sessao.emailConfirmado, isTrue);
        final salvo = jsonDecode(cofre.valor!) as Map;
        expect((salvo['cookie'], salvo['google'], salvo['desafio']), (_cookie, true, null));

        await sessao.conferirCodigo(' 123 ');
        expect(jsonDecode(pedidos.last.body), {
          'email': 'e@gmail.com',
          'otp': '123',
          'type': 'sign-in',
        });
      });

      test('explica a recusa e a troca que falhou', () async {
        final sessao = criar();
        await sessao.comecarGoogle();
        google.volta = volta('error=account_not_linked');
        await expectLater(sessao.terminarGoogle(), _falha(Falha.googleNaoLigado));
        google.volta = volta('error=access_denied');
        expect(await sessao.terminarGoogle(), isFalse);
        google.volta = volta('error=invalid_code');
        await expectLater(sessao.terminarGoogle(), _falha(Falha.googleIndisponivel));
        google.volta = volta('neon_auth_session_verifier=abc');
        troca = _json(null);
        await expectLater(sessao.terminarGoogle(), _falha(Falha.googleIndisponivel));
        expect(sessao.estado, isNot(EstadoSessao.dentro));
      });
    });

    test('confirma o e-mail com o código e troca a sessão', () async {
      final cofre = CofreFalso(jsonEncode({'cookie': _cookie, 'nome': 'E', 'email': 'e@e.co'}));
      final pedidos = <http.Request>[];
      final sessao = Sessao(
        cofre: cofre,
        cliente: MockClient((r) async {
          pedidos.add(r);
          return _json({'status': true}, 200, {
            if (r.url.path.endsWith('/verify-email'))
              'set-cookie': '__Secure-neon-auth.session_token=novo; Path=/',
          });
        }),
      );
      await sessao.iniciar();
      expect(sessao.emailConfirmado, isFalse);
      await sessao.pedirCodigoDeConfirmacao();
      expect(jsonDecode(pedidos.last.body), {'email': 'e@e.co', 'type': 'email-verification'});
      await sessao.confirmarEmail(' 123456 ');
      expect(jsonDecode(pedidos.last.body), {'email': 'e@e.co', 'otp': '123456'});
      expect(sessao.emailConfirmado, isTrue);
      expect(cofre.valor, contains('session_token=novo'));
    });

    test('sem "manter conectado", nada fica salvo no aparelho', () async {
      final cofre = CofreFalso();
      final pedidos = <http.Request>[];
      final sessao = Sessao(
        cofre: cofre,
        cliente: MockClient((r) async {
          pedidos.add(r);
          return _json(
            {
              'user': {'name': 'Eric', 'email': 'e@e.co'},
            },
            200,
            {'set-cookie': '$_cookie; Path=/'},
          );
        }),
      );
      await sessao.entrar('e@e.co', 'segredo123', manter: false);
      expect(sessao.estado, EstadoSessao.dentro);
      expect(cofre.valor, isNull);
      expect(jsonDecode(pedidos.single.body), containsPair('rememberMe', false));
      await sessao.mudarNome('Yuji');
      expect(cofre.valor, isNull);

      await sessao.entrar('e@e.co', 'segredo123');
      expect(cofre.valor, contains('session_token'));
    });

    test('sessão vencida no servidor leva ao login', () async {
      final cofre = CofreFalso(jsonEncode({'cookie': _cookie, 'nome': 'E', 'email': 'e@e.co'}));
      final sessao = Sessao(cofre: cofre, cliente: MockClient((_) async => _json(null)));
      await sessao.iniciar();
      expect(sessao.estado, EstadoSessao.dentro);
      await expectLater(sessao.token(), _falha(Falha.sessaoExpirada));
      expect(sessao.estado, EstadoSessao.fora);
      expect(cofre.valor, isNull);
    });

    test('no navegador, deixa o cookie com ele e busca o JWT em /token', () async {
      final pedidos = <http.Request>[];
      final sessao = Sessao(
        noNavegador: true,
        cofre: CofreFalso(),
        cliente: MockClient((r) async {
          pedidos.add(r);
          return switch (r.url.pathSegments.last) {
            'token' => _json({'token': jwtFalso(_daquiAPouco)}),
            _ => _json({
              'user': {'name': 'Eric', 'email': 'e@e.co'},
            }),
          };
        }),
      );
      await sessao.entrar('e@e.co', 'segredo123');
      expect(sessao.estado, EstadoSessao.dentro);
      expect(await sessao.token(), jwtFalso(_daquiAPouco));
      expect(pedidos, hasLength(3));
      for (final r in pedidos) {
        final nomes = r.headers.keys.map((k) => k.toLowerCase());
        expect(nomes, isNot(contains('cookie')));
        expect(nomes, isNot(contains('origin')));
      }
    });

    test('sem internet continua logado', () async {
      final sessao = Sessao(
        cofre: CofreFalso(jsonEncode({'cookie': _cookie, 'nome': 'E', 'email': 'e@e.co'})),
        cliente: MockClient((_) async => throw http.ClientException('sem rede')),
      );
      await sessao.iniciar();
      await expectLater(sessao.token(), _falha(Falha.semConexao));
      expect(sessao.estado, EstadoSessao.dentro);
    });

    test('troca nome e senha usando a sessão, e guarda o cookie novo', () async {
      final cofre = CofreFalso(jsonEncode({'cookie': _cookie, 'nome': 'E', 'email': 'e@e.co'}));
      final pedidos = <http.Request>[];
      final sessao = Sessao(
        cofre: cofre,
        cliente: MockClient((r) async {
          pedidos.add(r);
          if (r.url.path.endsWith('/change-password')) {
            if ((jsonDecode(r.body) as Map)['currentPassword'] != 'senha-velha') {
              return _json({'code': 'INVALID_PASSWORD'}, 400);
            }
            return _json({'token': 'x'}, 200, {
              'set-cookie': '__Secure-neon-auth.session_token=novo; Path=/',
            });
          }
          return _json({'status': true});
        }),
      );
      await sessao.iniciar();
      await sessao.mudarNome(' Yuji Ikeda ');
      expect(sessao.primeiroNome, 'Yuji');
      expect(pedidos.last.headers['Cookie'], _cookie);
      expect(jsonDecode(pedidos.last.body), {'name': 'Yuji Ikeda'});

      await expectLater(
        sessao.mudarSenha(atual: 'errada', nova: 'senha-nova'),
        _falha(Falha.senhaAtual),
      );
      await sessao.mudarSenha(atual: 'senha-velha', nova: 'senha-nova');
      expect((jsonDecode(pedidos.last.body) as Map)['revokeOtherSessions'], isTrue);
      expect(cofre.valor, contains('session_token=novo'));
      expect(cofre.valor, contains('Yuji Ikeda'));
      expect(cofre.valor, isNot(contains('senha')));
    });

    test('conferir a senha não troca a sessão, e senha errada é explicada', () async {
      final cofre = CofreFalso(jsonEncode({'cookie': _cookie, 'nome': 'E', 'email': 'e@e.co'}));
      final sessao = Sessao(
        cofre: cofre,
        cliente: MockClient((r) async {
          final certa = (jsonDecode(r.body) as Map)['password'] == 'certa';
          return certa
              ? _json({'user': <String, Object>{}}, 200, {'set-cookie': 'x.session_token=outro'})
              : _json({'code': 'INVALID_EMAIL_OR_PASSWORD'}, 401);
        }),
      );
      await sessao.iniciar();
      await expectLater(sessao.conferirSenha('errada'), _falha(Falha.senhaAtual));
      await sessao.conferirSenha('certa');
      expect(cofre.valor, contains(_cookie));
      expect(sessao.estado, EstadoSessao.dentro);
      await sessao.esquecer();
      expect(sessao.estado, EstadoSessao.fora);
      expect(cofre.valor, isNull);
    });

    test('traduz erros do login', () async {
      Future<void> tentar(int status, String codigo) => Sessao(
        cofre: CofreFalso(),
        cliente: MockClient((_) async => _json({'code': codigo}, status)),
      ).entrar('a@b.co', '12345678');
      await expectLater(tentar(401, 'INVALID_EMAIL_OR_PASSWORD'), _falha(Falha.credenciais));
      await expectLater(
        tentar(422, 'USER_ALREADY_EXISTS_USE_ANOTHER_EMAIL'),
        _falha(Falha.emailEmUso),
      );
      await expectLater(tentar(429, ''), _falha(Falha.muitasTentativas));
    });
  });

  /// Resposta do banco ao abrir. A carteira pedida é aberta, se existir.
  Map<String, Object?> abertura(Map<dynamic, dynamic> pedido) => {
    'atual': pedido['p_carteira'] == 'w2' ? 'w2' : 'w1',
    'conta_principal': pedido['p_carteira'] == 'w2' ? 'c2' : 'c1',
    'carteiras': [
      for (final (id, nome) in [('w1', 'Pessoal'), ('w2', 'Família')])
        {
          'id': id,
          'nome': nome,
          'icone': 'carteira',
          'principal': id == 'w1',
          'dono': id == 'w1',
          'papel': id == 'w1' ? 'admin' : 'leitura',
          'pessoas': 1,
        },
    ],
    'categorias': [
      {'id': 'k1', 'nome': 'Mão de obra', 'tipo': 'receita', 'icone': 'servico'},
    ],
    'planos': [
      {
        'id': 'familia',
        'nome': 'PRO Família',
        'centavos_mes': 1490,
        'desconto_anual': 20,
        'max_pessoas': 5,
        'max_carteiras': 10,
        'ordem': 2,
      },
    ],
    'assinatura': {
      'plano_id': 'familia',
      'periodo': 'anual',
      'situacao': 'cancelada',
      'origem': 'teste',
      'inicio': '2025-11-23T12:00:00+00:00',
      'valida_ate': '2025-12-23T12:00:00.123456+00:00',
    },
  };

  group('RepositorioNeon', () {
    String? lembrada;

    Future<(RepositorioNeon, List<http.Request>)> criar(
      http.Response? Function(http.Request) responder,
    ) async {
      final pedidos = <http.Request>[];
      final sessao = Sessao(
        cofre: CofreFalso(jsonEncode({'cookie': _cookie, 'nome': 'E', 'email': 'e@e.co'})),
        cliente: MockClient((_) async => _json({}, 200, {'set-auth-jwt': jwtFalso(_daquiAPouco)})),
      );
      await sessao.iniciar();
      final repo = RepositorioNeon(
        sessao,
        url: 'https://api/rest/v1',
        aoTrocarCarteira: (id) => lembrada = id,
        cliente: MockClient((r) async {
          pedidos.add(r);
          return responder(r) ??
              switch (r.url.path) {
                '/rest/v1/rpc/abrir_app' => _json(abertura(jsonDecode(r.body) as Map)),
                '/rest/v1/categorias' => _json([
                  {'id': 'k1', 'nome': 'Mão de obra', 'tipo': 'receita', 'icone': 'servico'},
                ]),
                _ => _json(<Object>[]),
              };
        }),
      );
      return (repo, pedidos);
    }

    test('abre com uma consulta só, e grava na carteira aberta', () async {
      final (repo, pedidos) = await criar(
        (r) => r.url.path.endsWith('/enviar_lancamentos') ? _json(['']) : null,
      );
      await Future.wait([
        repo.movimentos(const FiltroMovimentos()),
        repo.evolucao(DateTime(2025, 11), 5),
      ]);
      expect(pedidos.where((r) => r.url.path.endsWith('abrir_app')), hasLength(1));
      expect(pedidos, hasLength(3));
      expect(pedidos[1].url.queryParameters['carteira_id'], 'eq.w1');
      expect(jsonDecode(pedidos[2].body), {
        'p_ate': '2025-11-01',
        'p_meses': 5,
        'p_carteira': 'w1',
      });

      await repo.salvarMovimento(
        Movimento(
          tipo: Tipo.receita,
          centavos: 186305,
          descricao: 'Notebook',
          quando: DateTime(2025, 11, 23, 12, 29),
          categoriaId: 'k1',
        ),
      );
      expect(jsonDecode(pedidos.last.body), {
        'p_itens': [
          {
            'acao': 'criar',
            'id': matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')),
            'tipo': 'receita',
            'valor': '1863.05',
            'descricao': 'Notebook',
            'categoria_id': 'k1',
            'data_hora': '2025-11-23T12:29:00',
            'carteira_id': 'w1',
          },
        ],
      });
      expect(pedidos.last.headers['Authorization'], startsWith('Bearer '));
    });

    test('trocar de carteira muda os dados, a permissão e o que é lembrado', () async {
      final (repo, pedidos) = await criar(
        (r) => switch (r.url.path) {
          '/rest/v1/rpc/criar_convite' => _json('ABCD-1234-EF56'),
          '/rest/v1/rpc/aceitar_convite' => _json('w2'),
          _ => null,
        },
      );
      await repo.preparar();
      expect(repo.podeEditar, isTrue);
      expect(repo.plano('familia')?.centavosAno, 14304);
      expect(repo.assinatura?.cancelada, isTrue);
      expect(repo.assinatura?.periodo, Periodo.anual);
      expect(await repo.criarConvite('w1', Papel.editor), 'ABCD-1234-EF56');

      await repo.aceitarConvite('abcd 1234 ef56');
      expect(repo.carteira?.nome, 'Família');
      expect(repo.podeEditar, isFalse);
      await repo.movimentos(const FiltroMovimentos());
      expect(pedidos.last.url.queryParameters['carteira_id'], 'eq.w2');
      expect(lembrada, 'w2');
    });

    test('explica os limites dos planos', () async {
      for (final (codigo, falha) in [
        ('GF001', Falha.limiteCarteiras),
        ('GF002', Falha.precisaFamilia),
        ('GF003', Falha.carteiraCheia),
        ('GF004', Falha.conviteInvalido),
        ('GF005', Falha.semPermissao),
        ('42501', Falha.semPermissao),
        ('GF006', Falha.jaParticipa),
        ('GF007', Falha.precisaPro),
      ]) {
        final (repo, _) = await criar(
          (r) => r.url.path.endsWith('aceitar_convite') ? _json({'code': codigo}, 400) : null,
        );
        await expectLater(repo.aceitarConvite('x'), _falha(falha));
      }
    });

    test('Pix: cria e confere no serviço de pagamentos, com o login da pessoa', () async {
      final (repo, pedidos) = await criar(
        (r) => switch (r.url.path) {
          '/criar' => _json({
            'id': 'p1',
            'centavos': 990,
            'copia_e_cola': '0002',
            'qr': null,
            'vence_em': '2025-11-24T10:00:00Z',
            'teste': true,
          }),
          '/situacao' => _json({'situacao': 'pago'}),
          _ => null,
        },
      );
      final pix = await repo.criarPix('individual', Periodo.mensal);
      expect((pix.id, pix.centavos, pix.deTeste), ('p1', 990, true));
      expect(pedidos.last.url.host, isNot('api'));
      expect(pedidos.last.headers['Authorization'], startsWith('Bearer '));
      expect(jsonDecode(pedidos.last.body), {'plano': 'individual', 'periodo': 'mensal'});
      expect(await repo.verPix('p1'), SituacaoPix.pago);
      expect(pedidos.last.url.queryParameters, {'id': 'p1'});

      final (bloqueado, _) = await criar(
        (r) => r.url.path == '/criar' ? _json({'code': 'GF008'}, 400) : null,
      );
      await expectLater(
        bloqueado.criarPix('individual', Periodo.mensal),
        _falha(Falha.pixIndisponivel),
      );
    });

    test('percebe quando o plano voltou de uma conta apagada', () async {
      for (final voltou in [true, false]) {
        final (repo, _) = await criar(
          (r) => r.url.path == '/rest/v1/rpc/abrir_app'
              ? _json({...abertura(jsonDecode(r.body) as Map), 'plano_devolvido': voltou})
              : null,
        );
        await repo.preparar();
        expect(repo.planoDevolvido, voltou);
      }
    });

    test('operações automáticas: lança o que venceu ao abrir, e só então', () async {
      for (final (proxima, esperado) in [('2020-01-05', 2), ('2099-01-05', 0), (null, 0)]) {
        final (repo, pedidos) = await criar(
          (r) => switch (r.url.path) {
            '/rest/v1/rpc/abrir_app' => _json({
              ...abertura(jsonDecode(r.body) as Map),
              'proxima_automatica': proxima,
            }),
            '/rest/v1/rpc/lancar_automaticas' => _json(2),
            _ => null,
          },
        );
        await repo.preparar();
        expect(repo.lancadasAgora, esperado);
        final envios = pedidos.where((p) => p.url.path.endsWith('lancar_automaticas'));
        expect(envios, hasLength(esperado == 0 ? 0 : 1));
      }
      // Sem conseguir lançar, o app abre do mesmo jeito.
      final (repo, _) = await criar(
        (r) => switch (r.url.path) {
          '/rest/v1/rpc/abrir_app' => _json({
            ...abertura(jsonDecode(r.body) as Map),
            'proxima_automatica': '2020-01-05',
          }),
          '/rest/v1/rpc/lancar_automaticas' => _json({'code': 'GF007'}, 400),
          _ => null,
        },
      );
      await repo.preparar();
      expect(repo.lancadasAgora, 0);
      expect(repo.carteira, isNotNull);
    });

    test('análises, metas e automáticas conversam com o banco', () async {
      final (repo, pedidos) = await criar(
        (r) => switch ((r.method, r.url.path)) {
          ('POST', '/rest/v1/rpc/analise_categorias') => _json({
            'parcial': true,
            'categorias': [
              {
                'id': null,
                'nome': 'Sem categoria',
                'icone': 'etiqueta',
                'total': 30,
                'ate_hoje': 20.5,
                'anterior': 10,
                'quantidade': 2,
              },
            ],
          }),
          ('POST', '/rest/v1/rpc/analise_categoria') => _json({
            'historico': [
              {'mes': '2025-09-01', 'total': 0},
              {'mes': '2025-10-01', 'total': 100},
              {'mes': '2025-11-01', 'total': 40.1},
            ],
            'quantidade': 1,
            'maiores': [
              {'data_hora': '2025-11-02T10:00:00', 'descricao': 'Feira', 'valor': 40.1},
            ],
            'descricoes': [
              {'descricao': 'Feira', 'total': 40.1, 'vezes': 1},
            ],
          }),
          ('GET', '/rest/v1/automaticas_com_data') => _json([
            {
              'id': 'a1',
              'tipo': 'despesa',
              'valor': 900,
              'descricao': 'Aluguel',
              'categoria_id': null,
              'frequencia': 'mensal',
              'inicio': '2025-01-31',
              'vezes': 12,
              'feitas': 10,
              'pausada': false,
              'proxima': '2025-11-30',
            },
          ]),
          ('GET', '/rest/v1/metas_com_total') => _json([
            {
              'id': 'm1',
              'nome': 'Viagem',
              'icone': 'viagem',
              'alvo': 3000,
              'prazo': '2026-02-10',
              'guardado': 400,
            },
          ]),
          ('POST', _) when !r.url.path.contains('/rpc/') => http.Response('', 201),
          ('PATCH' || 'DELETE', _) => http.Response('', 204),
          _ => null,
        },
      );
      final hoje = DateTime(2025, 11, 23);
      final analise = await repo.analisarCategorias(DateTime(2025, 11), Tipo.despesa, hoje: hoje);
      expect(analise.parcial, isTrue);
      expect(analise.categorias.single.mudou, 1050);

      final detalhe = await repo.analisarCategoria(null, Tipo.despesa, DateTime(2025, 11));
      expect(detalhe.total, 4010);
      // Novembro ainda não acabou: fica fora da média. Setembro é antes de começar.
      expect(detalhe.media(hoje, anual: false), 10000);
      expect(detalhe.media(DateTime(2026, 5), anual: false), 7005);

      final a = (await repo.automaticas()).single;
      expect((a.faltam, a.proxima, a.centavosPorMes), (2, DateTime(2025, 11, 30), 90000));
      final meta = (await repo.metas()).single;
      expect((meta.falta, meta.porMes(hoje), meta.conquistada), (260000, 86667, false));
      expect(meta.porMes(DateTime(2026, 3)), isNull, reason: 'o prazo passou');

      pedidos.clear();
      await repo.guardarNaMeta('m1', -5000, hoje);
      expect(jsonDecode(pedidos.single.body), {
        'meta_id': 'm1',
        'carteira_id': repo.carteira!.id,
        'valor': '-50.00',
        'data': '2025-11-23',
      });
      pedidos.clear();
      await repo.salvarAutomatica(a);
      final envio = pedidos.first;
      expect((envio.method, envio.url.queryParameters['id']), ('PATCH', 'eq.a1'));
      expect((jsonDecode(envio.body) as Map).containsKey('tipo'), isFalse);
      expect(pedidos.last.url.path, endsWith('abrir_app'), reason: 'a de hoje já entra');
    });

    test('importação: confere repetidos, grava em partes e lê o histórico', () async {
      final (repo, pedidos) = await criar(
        (r) => switch (r.url.path) {
          '/rest/v1/rpc/conferir_importacao' => _json([0, 2]),
          '/rest/v1/rpc/importar_movimentos' => _json(1),
          '/rest/v1/importacoes' => _json([
            {
              'id': 'i1',
              'arquivo': 'a.xlsx',
              'quantidade': 2,
              'criada_em': '2025-11-23T12:00:00+00:00',
            },
          ]),
          _ => null,
        },
      );
      final itens = [
        for (var i = 0; i < 5001; i++)
          ItemImportado(
            tipo: Tipo.despesa,
            centavos: 1050,
            descricao: 'item $i',
            quando: DateTime(2025, 11, 23),
            categoria: 'Mercado',
          ),
      ];
      expect(await repo.repetidos(itens), {0, 2, 5000, 5002});
      expect(await repo.importar('a.xlsx', itens, {0, 5000}), 2);
      final envios = [
        for (final p in pedidos)
          if (p.url.path.endsWith('importar_movimentos')) jsonDecode(p.body) as Map,
      ];
      expect([for (final e in envios) e['p_arquivo']], ['a.xlsx (1)', 'a.xlsx (2)']);
      expect([for (final e in envios) (e['p_itens'] as List).length], [5000, 1]);
      expect(envios.first['p_id'], isNot(envios.last['p_id']));
      expect(envios.first['p_id'], matches(RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$')));
      expect((envios.first['p_itens'] as List).first, {
        'tipo': 'despesa',
        'valor': '10.50',
        'descricao': 'item 0',
        'data_hora': '2025-11-23T00:00:00',
        'categoria': 'Mercado',
        'icone': null,
        'importar': true,
      });
      expect((envios.first['p_itens'] as List)[1]['importar'], isFalse);

      // Uma parte sem nada marcado nem é enviada; e o corte é na virada do dia.
      pedidos.clear();
      final emDoisDias = [
        for (final (i, item) in itens.indexed)
          ItemImportado(
            tipo: item.tipo,
            centavos: item.centavos,
            descricao: item.descricao,
            quando: DateTime(2025, 11, i < 4000 ? 23 : 22),
          ),
      ];
      expect(await repo.importar('b.xlsx', emDoisDias, {4000}), 1);
      final unico = jsonDecode(
        pedidos.singleWhere((p) => p.url.path.endsWith('importar_movimentos')).body,
      ) as Map;
      expect(unico['p_arquivo'], 'b.xlsx');
      expect(unico['p_itens'], hasLength(1001));
      expect((await repo.importacoes()).single.quantidade, 2);
    });

    test('token recusado é renovado e a chamada repetida', () async {
      var recusas = 0;
      final (repo, _) = await criar((r) {
        if (r.url.path.endsWith('/saldos_contas') && recusas++ == 0) {
          return http.Response('{}', 401);
        }
        return null;
      });
      expect(await repo.contas(), isEmpty);
      expect(recusas, 2);
    });

    test('depois de uma falha, tenta preparar de novo', () async {
      var falhar = true;
      final (repo, _) = await criar((r) => falhar ? http.Response('erro', 500) : null);
      await expectLater(repo.contas(), _falha(Falha.desconhecida));
      falhar = false;
      expect(await repo.contas(), isEmpty);
    });

    test('explica nome repetido e item em uso', () async {
      final (repo, _) = await criar(
        (r) => r.url.path.endsWith('/contas') && r.method != 'GET'
            ? _json({'code': r.method == 'DELETE' ? '23503' : '23505'}, 409)
            : null,
      );
      await expectLater(repo.salvarConta(nome: 'Banco'), _falha(Falha.nomeRepetido));
      await expectLater(repo.excluirConta('x'), _falha(Falha.emUso));
    });

    test('monta os filtros e codifica a busca', () async {
      final (repo, pedidos) = await criar((_) => null);
      await repo.movimentos(
        FiltroMovimentos(tipo: Tipo.receita, mes: DateTime(2025, 12), busca: 'mão de "100%'),
      );
      final consulta = pedidos.last.url.queryParametersAll;
      expect(consulta['data_hora'], ['gte.2025-12-01T00:00:00', 'lt.2026-01-01T00:00:00']);
      expect(consulta['tipo'], ['eq.receita']);
      expect(consulta['or'], ['(descricao.ilike."*mão de _100_*")']);
      expect(pedidos.last.url.toString(), isNot(contains('+')));

      await repo.movimentos(const FiltroMovimentos(busca: 'mão'));
      expect(
        pedidos.last.url.queryParameters['or'],
        '(descricao.ilike."*mão*",categoria_id.in.(k1))',
      );
    });
  });
}
