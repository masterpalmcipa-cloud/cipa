import 'package:cipa_denuncias/core/saas/saas_access_policy.dart';
import 'package:cipa_denuncias/models/empresa.dart';
import 'package:cipa_denuncias/models/saas_billing.dart';
import 'package:cipa_denuncias/models/usuario_admin.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Empresa baseEmpresa(SaasBilling? billing) => Empresa(
        id: 'e1',
        nome: 'Empresa',
        slug: 'emp',
        whatsapp: '5511999999999',
        ativo: true,
        permitirAnonima: true,
        permitirIdentificada: true,
        saasBilling: billing,
      );

  UsuarioAdmin baseUsuario({
    String? plano,
    String? status,
    DateTime? trialFim,
  }) =>
      UsuarioAdmin(
        id: 'u1',
        nome: 'Admin',
        email: 'a@test.com',
        empresaId: 'e1',
        role: 'admin',
        ativo: true,
        planoContrato: plano,
        assinaturaStatus: status,
        trialFim: trialFim,
      );

  group('SaasAccessPolicy.operacaoLiberada', () {
    test('pendente_escolha bloqueia', () {
      final u = baseUsuario(plano: 'pendente_escolha', status: 'pendente_escolha');
      final e = baseEmpresa(const SaasBilling(planoContrato: 'pendente_escolha', assinaturaStatus: 'pendente_escolha'));
      expect(SaasAccessPolicy.operacaoLiberada(empresa: e, usuario: u), false);
    });

    test('free em_trial com trialFim futuro libera', () {
      final fim = DateTime.now().add(const Duration(days: 3));
      final u = baseUsuario(plano: 'free', status: 'em_trial', trialFim: fim);
      final e = baseEmpresa(SaasBilling(planoContrato: 'free', assinaturaStatus: 'em_trial', trialFim: fim));
      expect(SaasAccessPolicy.operacaoLiberada(empresa: e, usuario: u), true);
    });

    test('free em_trial com trialFim passado bloqueia', () {
      final fim = DateTime.now().subtract(const Duration(days: 1));
      final u = baseUsuario(plano: 'free', status: 'em_trial', trialFim: fim);
      final e = baseEmpresa(SaasBilling(planoContrato: 'free', assinaturaStatus: 'em_trial', trialFim: fim));
      expect(SaasAccessPolicy.operacaoLiberada(empresa: e, usuario: u), false);
    });
  });

  group('SaasAccessPolicy.rotaLiberadaSemAssinaturaAtiva', () {
    test('login e assinatura liberados', () {
      expect(SaasAccessPolicy.rotaLiberadaSemAssinaturaAtiva('/admin/login'), true);
      expect(SaasAccessPolicy.rotaLiberadaSemAssinaturaAtiva('/admin/assinatura'), true);
    });

    test('dashboard não liberado', () {
      expect(SaasAccessPolicy.rotaLiberadaSemAssinaturaAtiva('/admin/dashboard'), false);
    });
  });
}
