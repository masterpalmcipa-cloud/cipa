import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Informações de privacidade e LGPD (texto informativo — ajuste jurídico conforme sua operação).
class PrivacidadeLgpdScreen extends StatelessWidget {
  const PrivacidadeLgpdScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacidade e LGPD'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/');
            }
          },
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'MasterPalm CIPA — privacidade e proteção de dados',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  'Última atualização: texto modelo para transparência. Revise com assessoria jurídica antes de publicar em produção.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 24),
                _sec(context, '1. Quem somos', _p1),
                _sec(context, '2. Dados tratados', _p2),
                _sec(context, '3. Finalidades e bases legais (LGPD)', _p3),
                _sec(context, '4. Prazos e retenção', _p4),
                _sec(context, '5. Direitos do titular', _p5),
                _sec(context, '6. Segurança', _p6),
                _sec(context, '7. Encarregado / contato', _p7),
                const SizedBox(height: 32),
                OutlinedButton(
                  onPressed: () => context.go('/admin/login'),
                  child: const Text('Ir ao login do painel'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static Widget _sec(BuildContext context, String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          Text(body, style: Theme.of(context).textTheme.bodyMedium),
        ],
      ),
    );
  }
}

const _p1 =
    'A plataforma MasterPalm CIPA é operada para oferecer canal de manifestações (denúncias), '
    'apoio e ferramentas administrativas às empresas contratantes. O tratamento de dados pessoais '
    'segue a Lei nº 13.709/2018 (LGPD).';

const _p2 =
    'Podem ser tratados, conforme o uso do serviço: dados de cadastro de administradores (nome, e-mail), '
    'dados inseridos em manifestações (que podem incluir dados sensíveis quando o denunciante os informar), '
    'registros operacionais (status, histórico interno autorizado), logs técnicos e identificadores de sessão.';

const _p3 =
    'Finalidades típicas: execução do contrato e provisão do serviço; cumprimento de obrigação legal ou regulatória; '
    'proteção da vida ou segurança; tutela da saúde em procedimento profissional; legítimo interesse com avaliação de expectativa '
    'do titular (como registro de incidentes e melhoria de segurança), observados os princípios da LGPD. A base legal exata '
    'depende do caso concreto e deve ser detalhada na política da sua empresa e no registro de operações (RIPD), quando aplicável.';

const _p4 =
    'Os dados são mantidos pelo tempo necessário para cumprir as finalidades, prazos legais e resolução de litígios. '
    'Manifestações e trilhas de auditoria podem exigir retenção alinhada à política interna da empresa e à legislação trabalhista '
    'e de compliance.';

const _p5 =
    'Nos termos da LGPD, o titular pode solicitar confirmação de tratamento, acesso, correção, anonimização, portabilidade, '
    'eliminação de dados desnecessários, informação sobre compartilhamentos e revogação de consentimento quando esta for a base. '
    'Pedidos devem ser encaminhados ao canal indicado abaixo; respostas em prazos razoáveis conforme a lei.';

const _p6 =
    'Adotamos medidas técnicas e organizacionais adequadas ao risco, incluindo controle de acesso por perfil, '
    'comunicação com serviços em nuvem e boas práticas de segurança. Nenhum sistema é isento de risco; em caso de incidente '
    'relevante, avalie comunicação às autoridades e titulares conforme a LGPD.';

const _p7 =
    'Para exercer direitos ou dúvidas sobre privacidade, utilize o contato oficial do operador MasterPalm / da empresa contratante '
    'informado no contrato ou no painel administrativo. Inclua e-mail de suporte e, se houver, encarregado de dados (DPO) '
    'com canal dedicado.';
