import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Termos de uso do serviço MasterPalm CIPA (texto modelo — revisão jurídica recomendada).
class TermosDeUsoScreen extends StatelessWidget {
  const TermosDeUsoScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Termos de uso'),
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
                  'Termos de uso — MasterPalm CIPA',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Text(
                  'Última atualização: texto modelo. Adequação jurídica e comercial é responsabilidade do contratante.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                const SizedBox(height: 24),
                _sec(context, '1. Aceitação', _t1),
                _sec(context, '2. Descrição do serviço', _t2),
                _sec(context, '3. Cadastro, acesso e contas', _t3),
                _sec(context, '4. Planos, pagamentos e trial', _t4),
                _sec(context, '5. Uso permitido e conduta', _t5),
                _sec(context, '6. Conteúdo, denúncias e sigilo', _t6),
                _sec(context, '7. Propriedade intelectual', _t7),
                _sec(context, '8. Disponibilidade e suporte', _t8),
                _sec(context, '9. Limitação de responsabilidade', _t9),
                _sec(context, '10. Privacidade e dados', _t10),
                _sec(context, '11. Alterações dos termos', _t11),
                _sec(context, '12. Lei aplicável e foro', _t12),
                const SizedBox(height: 32),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    OutlinedButton(
                      onPressed: () => context.go('/privacidade'),
                      child: const Text('Política de privacidade (LGPD)'),
                    ),
                    FilledButton(
                      onPressed: () => context.go('/'),
                      child: const Text('Voltar ao início'),
                    ),
                  ],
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

const _t1 =
    'Ao criar conta, acessar ou utilizar o MasterPalm CIPA, você declara ter lido e concordado com estes Termos. '
    'Se não concordar, não utilize o serviço. A empresa contratante (tenant) é responsável por informar seus colaboradores '
    'sobre o canal de manifestações conforme suas políticas internas.';

const _t2 =
    'O MasterPalm CIPA é uma plataforma em nuvem para canal de denúncias e manifestações internas, gestão administrativa '
    'associada (protocolos, tratativas, relatórios conforme funcionalidades contratadas), e módulos opcionais como apoio '
    'psicológico institucional quando habilitados. O escopo exato segue o plano contratado e as configurações da empresa.';

const _t3 =
    'O acesso ao painel administrativo requer cadastro válido, perfil autorizado e, quando aplicável, verificação de e-mail. '
    'Você é responsável pela confidencialidade das credenciais e pelas atividades realizadas na sua conta. '
    'O operador poderá suspender ou encerrar contas em caso de uso indevido, fraude ou violação destes Termos.';

const _t4 =
    'Os planos, valores, forma de pagamento (ex.: Mercado Pago), períodos de teste e renovações estão descritos no fluxo de '
    'contratação e na área de assinatura do painel. Atrasos ou inadimplência podem resultar em bloqueio de funcionalidades '
    'até regularização, conforme política comercial vigente.';

const _t5 =
    'É proibido utilizar o serviço para fins ilícitos, violar direitos de terceiros, tentar acessar dados ou sistemas sem '
    'autorização, sobrecarregar a infraestrutura de forma abusiva ou extrair dados de forma automatizada não permitida. '
    'A empresa contratante deve usar o canal de denúncias de acordo com a legislação trabalhista e políticas internas.';

const _t6 =
    'As manifestações registradas são de responsabilidade do titular das informações e da empresa para tratamento interno. '
    'O MasterPalm fornece ferramentas técnicas; a análise jurídica, sindical ou disciplinar dos casos cabe à contratante. '
    'Recursos de sigilo, anonimato e retenção dependem da configuração e conformidade adotada por cada empresa.';

const _t7 =
    'A marca, software, documentação e elementos visuais do MasterPalm CIPA são protegidos. É concedida licença de uso '
    'não exclusiva e intransferível, limitada ao período e escopo contratados. Não é permitida engenharia reversa, '
    'revenda não autorizada nem uso da plataforma para concorrência desleal ao serviço.';

const _t8 =
    'O serviço é prestado com padrões razoáveis de disponibilidade. Podem ocorrer manutenções programadas ou correções '
    'urgentes. O suporte segue os canais informados (e-mail, WhatsApp comercial, conforme contrato). Não há garantia '
    'de resultado específico em processos internos da empresa cliente.';

const _t9 =
    'Na extensão máxima permitida pela lei aplicável, o operador não se responsabiliza por danos indiretos, lucros cessantes, '
    'interrupções de negócio ou decisões tomadas com base em dados exibidos no painel. A responsabilidade total, se '
    'comprovada, ficará limitada ao valor pago pelo cliente nos últimos doze meses, salvo disposição legal em contrário.';

const _t10 =
    'O tratamento de dados pessoais segue a Política de Privacidade e a LGPD, conforme descrito na página dedicada. '
    'Ao usar o serviço, você reconhece a coleta e o uso necessários à operação da plataforma.';

const _t11 =
    'Estes Termos podem ser atualizados. Alterações relevantes serão comunicadas por meios razoáveis (ex.: aviso no painel '
    'ou e-mail). O uso continuado após a vigência constitui aceitação. Versões anteriores podem ser solicitadas ao suporte.';

const _t12 =
    'Ficam eleitos o foro da comarca de domicílio do contratante ou outro definido em contrato escrito, e a legislação '
    'brasileira, salvo norma consumerista ou trabalhista imperativa em favor do usuário final que não possa ser afastada.';
