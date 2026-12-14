// Synapticom Suporte: cartão "Acesso sem clique" (decisão do usuário em 08/12/2026: o cliente escolhe).
//
// Desligado (padrão): cada acesso só começa com o clique em "Aceitar" (approve-mode = click).
// Ligado: o programa cria uma senha forte, guarda como senha permanente, passa a aceitar só por
// senha (approve-mode = password, verification-method = use-permanent-password) e manda ID + senha
// para o ADM da Synapticom (routes/suporteRemoto.js do painel-admin), que guarda cifrada.
// Desligar volta para o clique, troca a senha por uma que ninguém conhece e avisa o ADM.
// Endereço e token do ADM vêm do build (BUILTIN_SETTINGS syn-adm-url / syn-adm-token, ver
// aplicar_synapticom em src/common.rs).
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:http/http.dart' as http;

const _azul = Color(0xFF111F9E);
const _cinza = Color(0xFF475569);

// No Android o mesmo cartão fica na aba Compartilhar Tela (mobile/pages/server_page.dart).
String get _oQue => isAndroid ? 'aparelho' : 'computador';

Future<String> _nomeDoAparelho() async {
  if (!isAndroid) return Platform.localHostname;
  try {
    final a = await DeviceInfoPlugin().androidInfo;
    return '${a.manufacturer} ${a.model}'.trim();
  } catch (_) {
    return 'Android';
  }
}

String _aleatorio(int tamanho) {
  const letras = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789';
  final r = Random.secure();
  return List.generate(tamanho, (_) => letras[r.nextInt(letras.length)]).join();
}

class SynapticomSemCliqueCard extends StatefulWidget {
  const SynapticomSemCliqueCard({Key? key}) : super(key: key);

  @override
  State<SynapticomSemCliqueCard> createState() => _SynapticomSemCliqueCardState();
}

class _SynapticomSemCliqueCardState extends State<SynapticomSemCliqueCard> {
  bool? _ligado;
  bool _ocupado = false;
  String _aviso = '';

  @override
  void initState() {
    super.initState();
    _ler();
  }

  Future<void> _ler() async {
    final modo = await bind.mainGetOption(key: kOptionApproveMode);
    final metodo = await bind.mainGetOption(key: kOptionVerificationMethod);
    if (!mounted) return;
    setState(() => _ligado = modo == 'password' && metodo == kUsePermanentPassword);
  }

  Future<String> _segredoDoDispositivo() async {
    var segredo = bind.mainGetLocalOption(key: 'syn-segredo');
    if (segredo.length < 32) {
      segredo = _aleatorio(48);
      await bind.mainSetLocalOption(key: 'syn-segredo', value: segredo);
    }
    return segredo;
  }

  // Avisa o ADM. Devolve a mensagem de erro ou '' quando deu certo.
  Future<String> _avisarAdm(bool semClique, String? senha) async {
    final url = bind.mainGetBuildinOption(key: 'syn-adm-url');
    final token = bind.mainGetBuildinOption(key: 'syn-adm-token');
    if (url.isEmpty || token.isEmpty) return 'Programa sem o endereço do suporte.';
    try {
      final corpo = jsonEncode({
        'id': await bind.mainGetMyId(),
        'segredo': await _segredoDoDispositivo(),
        'sem_clique': semClique,
        if (senha != null) 'senha': senha,
        'computador': await _nomeDoAparelho(),
        'usuario_windows': isAndroid ? '' : (Platform.environment['USERNAME'] ?? ''),
        'versao': await bind.mainGetVersion(),
      });
      final r = await http
          .post(Uri.parse('$url/api/suporte-remoto/publico/dispositivo'),
              headers: {'Content-Type': 'application/json', 'X-Synapticom-Suporte': token}, body: corpo)
          .timeout(const Duration(seconds: 20));
      if (r.statusCode == 200) return '';
      try {
        return (jsonDecode(r.body)['error'] ?? 'Erro ${r.statusCode}').toString();
      } catch (_) {
        return 'Erro ${r.statusCode}';
      }
    } catch (_) {
      return 'Sem conexão com o suporte. Confira a internet e tente de novo.';
    }
  }

  Future<void> _voltarParaClique() async {
    await bind.mainSetOption(key: kOptionApproveMode, value: 'click');
    await bind.mainSetOption(key: kOptionVerificationMethod, value: '');
    await bind.mainSetPermanentPasswordWithResult(password: _aleatorio(32));
  }

  Future<void> _ligar() async {
    final confirmou = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Permitir acesso sem clique?'),
        content: SizedBox(
          width: 420,
          child: Text(
            'O suporte da Synapticom vai poder entrar neste $_oQue sem ninguém tocar em Aceitar, '
            'por exemplo fora do horário, com o $_oQue sozinho.\n\n'
            'O programa cria uma senha forte e manda só para o sistema da Synapticom, onde fica guardada '
            'com registro de quem a usa. Enquanto alguém estiver conectado, o programa mostra quem é.\n\n'
            'Você pode desligar a qualquer momento por este mesmo cartão.',
            style: const TextStyle(height: 1.45),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancelar')),
          ElevatedButton(
            // Azul cheio com texto branco: no tema escuro o padrão ficava sem contraste.
            style: ElevatedButton.styleFrom(backgroundColor: _azul, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Permitir'),
          ),
        ],
      ),
    );
    if (confirmou != true) return;
    setState(() {
      _ocupado = true;
      _aviso = '';
    });
    final senha = _aleatorio(20);
    var erro = '';
    if (!await bind.mainSetPermanentPasswordWithResult(password: senha)) {
      erro = 'Não foi possível criar a senha neste $_oQue.';
    } else {
      erro = await _avisarAdm(true, senha);
      if (erro.isEmpty) {
        await bind.mainSetOption(key: kOptionVerificationMethod, value: kUsePermanentPassword);
        await bind.mainSetOption(key: kOptionApproveMode, value: 'password');
      } else {
        await _voltarParaClique();
      }
    }
    await _ler();
    if (mounted) {
      setState(() {
        _ocupado = false;
        _aviso = erro;
      });
    }
  }

  Future<void> _desligar() async {
    setState(() {
      _ocupado = true;
      _aviso = '';
    });
    // Primeiro desliga aqui (o que vale é este computador); depois avisa o ADM.
    await _voltarParaClique();
    final erro = await _avisarAdm(false, null);
    await _ler();
    if (mounted) {
      setState(() {
        _ocupado = false;
        _aviso = erro.isEmpty ? '' : 'Desligado aqui. $erro';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if ((!isAndroid && !bind.mainIsInstalled()) || _ligado == null) return const Offstage();
    final ligado = _ligado!;
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFE2E8F0)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(ligado ? Icons.lock_open : Icons.touch_app, size: 18, color: ligado ? const Color(0xFF047857) : _azul),
            const SizedBox(width: 6),
            const Expanded(
              child: Text('Acesso sem clique', style: TextStyle(color: _azul, fontWeight: FontWeight.bold, fontSize: 13)),
            ),
          ]),
          const SizedBox(height: 6),
          Text(
            ligado
                ? 'Ligado: o suporte da Synapticom entra sem você clicar. Desligue quando quiser.'
                : 'Desligado: cada acesso precisa que alguém toque em Aceitar.',
            style: const TextStyle(color: _cinza, fontSize: 12, height: 1.4),
          ),
          if (_aviso.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_aviso, style: const TextStyle(color: Color(0xFFB91C1C), fontSize: 12, height: 1.35)),
            ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: ligado ? const Color(0xFFB91C1C) : _azul,
                side: BorderSide(color: ligado ? const Color(0xFFFCA5A5) : _azul),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _ocupado ? null : (ligado ? _desligar : _ligar),
              child: Text(_ocupado ? 'Aguarde…' : (ligado ? 'Desligar' : 'Permitir')),
            ),
          ),
        ],
      ),
    );
  }
}
