import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gestor_de_estoque/app/local_context_lifecycle.dart';
import 'package:gestor_de_estoque/app/shell/shell_profile.dart';
import 'package:gestor_de_estoque/app/theme/app_theme.dart';
import 'package:gestor_de_estoque/features/sales/application/use_cases/register_sale_use_case.dart';
import 'package:gestor_de_estoque/features/sales/domain/entities/sale_reference_data.dart';
import 'package:gestor_de_estoque/features/sales/domain/entities/sale_sync.dart';
import 'package:gestor_de_estoque/features/sales/domain/repositories/sales_repository.dart';
import 'package:gestor_de_estoque/features/sales/presentation/pages/sales_page.dart';
import 'package:gestor_de_estoque/features/sales/sales_providers.dart';

void main() {
  testWidgets('registra venda real e não exibe fallback de sessão', (
    tester,
  ) async {
    final repository = _Repository();
    await tester.pumpWidget(_page(repository));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selecionar cliente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cliente Real'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Adicionar produto'));
    await tester.tap(find.text('Adicionar produto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Produto Drift').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Registrar venda'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registrar venda'));
    await tester.pumpAndSettle();

    expect(repository.draft?.clientId, '201');
    expect(repository.draft?.items.single.productId, '101');
    expect(find.textContaining('registrada localmente'), findsOneWidget);
    expect(find.textContaining('Somente nesta sessão'), findsNothing);
    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
    expect(scaffold.drawer, isNull);
  });

  testWidgets('busca cliente por nome, código e cidade antes da seleção', (
    tester,
  ) async {
    await tester.pumpWidget(
      _page(_Repository(), references: _searchReferences()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Selecionar cliente'));
    await tester.pumpAndSettle();

    final search = find.byType(TextField);
    await tester.enterText(search, 'CLIENTE REAL');
    await tester.pump();
    expect(find.text('Cliente Real'), findsOneWidget);
    expect(find.text('Cliente Exemplo'), findsNothing);

    await tester.enterText(search, 'cli-202');
    await tester.pump();
    expect(find.text('Cliente Exemplo'), findsOneWidget);
    expect(find.text('Cliente Real'), findsNothing);

    await tester.enterText(search, 'BELÉM');
    await tester.pump();
    expect(find.text('Cliente Real'), findsOneWidget);
    expect(find.text('Cliente Exemplo'), findsNothing);

    await tester.enterText(search, 'sem resultado');
    await tester.pump();
    expect(
      find.text('Nenhum cliente encontrado para essa busca.'),
      findsOneWidget,
    );

    await tester.enterText(search, 'cli-202');
    await tester.pump();
    await tester.tap(find.text('Cliente Exemplo'));
    await tester.pumpAndSettle();
    expect(find.text('Cliente Exemplo'), findsOneWidget);
    expect(find.text('Trocar cliente'), findsOneWidget);
  });

  testWidgets('busca produto por nome e SKU antes de adicionar', (
    tester,
  ) async {
    await tester.pumpWidget(
      _page(_Repository(), references: _searchReferences()),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Adicionar produto'));
    await tester.tap(find.text('Adicionar produto'));
    await tester.pumpAndSettle();

    final search = find.byType(TextField);
    await tester.enterText(search, 'SKU-102');
    await tester.pump();
    expect(find.text('Produto Exemplo'), findsOneWidget);
    expect(find.text('Produto Drift'), findsNothing);
    expect(find.text('Preço restrito'), findsOneWidget);

    await tester.enterText(search, 'produto drift');
    await tester.pump();
    expect(find.text('Produto Drift'), findsOneWidget);
    expect(find.text('Produto Exemplo'), findsNothing);

    await tester.enterText(search, 'sem resultado');
    await tester.pump();
    expect(
      find.text('Nenhum produto encontrado para essa busca.'),
      findsOneWidget,
    );

    await tester.enterText(search, 'sku-102');
    await tester.pump();
    await tester.tap(find.text('Produto Exemplo'));
    await tester.pumpAndSettle();
    expect(find.text('Produto Exemplo'), findsOneWidget);
    expect(find.text('Preço restrito'), findsNothing);
  });

  testWidgets('alterna entre nova venda e histórico sem descartar o rascunho', (
    tester,
  ) async {
    await tester.pumpWidget(
      _page(_Repository(), references: _searchReferences()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Selecionar cliente'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cliente Real'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Adicionar produto'));
    await tester.tap(find.text('Adicionar produto'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Produto Drift'));
    await tester.pumpAndSettle();

    await _returnToSalesTop(tester);
    await _ensureVisibleAndTap(tester, _salesSegment('Histórico'));
    expect(find.text('Nenhuma venda registrada ainda'), findsOneWidget);

    await _ensureVisibleAndTap(tester, _salesSegment('Nova venda'));
    expect(find.text('Venda em andamento'), findsOneWidget);
    expect(find.text('Cliente Real'), findsOneWidget);
    expect(find.text('Produto Drift'), findsOneWidget);
    expect(find.byTooltip('Remover produto'), findsOneWidget);
    expect(find.byTooltip('Diminuir quantidade'), findsOneWidget);
    expect(find.byTooltip('Aumentar quantidade'), findsOneWidget);
  });

  testWidgets('histórico usa dados reais, data e estados operacionais', (
    tester,
  ) async {
    await tester.pumpWidget(
      _page(
        _Repository(),
        persistedSales: [
          PersistedSaleSummary(
            localSaleId: 'sale-pending',
            clientName: 'Cliente Pendente',
            createdAt: DateTime(2026, 9, 22, 10, 32),
            status: SaleSyncStatus.pending,
            itemCount: 2,
            proposalRevision: 0,
          ),
          PersistedSaleSummary(
            localSaleId: 'sale-confirmed',
            clientName: 'Cliente Confirmado',
            createdAt: DateTime(2026, 9, 21, 9, 15),
            status: SaleSyncStatus.confirmed,
            itemCount: 1,
            proposalRevision: 0,
          ),
          PersistedSaleSummary(
            localSaleId: 'sale-review',
            clientName: 'Cliente em Revisão',
            createdAt: DateTime(2026, 9, 20, 8),
            status: SaleSyncStatus.requiresAcceptance,
            itemCount: 1,
            proposalRevision: 2,
            proposalJson: '{"raw":"proposal"}',
            lastError: 'internal failure',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await _ensureVisibleAndTap(tester, _salesSegment('Histórico'));

    expect(find.text('Cliente Pendente'), findsOneWidget);
    expect(find.text('22/09/2026 • 10:32'), findsOneWidget);
    expect(find.text('Pendente'), findsOneWidget);
    expect(find.text('Confirmada'), findsOneWidget);
    expect(find.text('Revisão necessária'), findsWidgets);
    expect(find.text('Aceitar proposta'), findsOneWidget);
    expect(find.textContaining('raw'), findsNothing);
    expect(find.textContaining('internal failure'), findsNothing);

    await tester.enterText(find.byType(TextField), '  SALE-CONFIRMED ');
    await tester.pump();
    expect(find.text('Cliente Confirmado'), findsOneWidget);
    expect(find.text('Cliente Pendente'), findsNothing);

    await tester.enterText(find.byType(TextField), 'sem correspondência');
    await tester.pump();
    expect(find.text('Nenhuma venda encontrada'), findsOneWidget);
  });

  testWidgets('falha no aceite orienta sem expor a exceção', (tester) async {
    await tester.pumpWidget(
      _page(
        _Repository(),
        persistedSales: [
          PersistedSaleSummary(
            localSaleId: 'sale-review',
            clientName: 'Cliente em Revisão',
            createdAt: DateTime(2026, 9, 20, 8),
            status: SaleSyncStatus.requiresAcceptance,
            itemCount: 1,
            proposalRevision: 2,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    await _ensureVisibleAndTap(tester, _salesSegment('Histórico'));
    await _materializeAndTap(tester, find.text('Aceitar proposta'));
    expect(
      find.textContaining('Não foi possível aceitar o ajuste'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Sincronização de vendas indisponível'),
      findsNothing,
    );
    expect(find.textContaining('Bad state'), findsNothing);
  });

  testWidgets('fechar seletor não altera cliente nem carrinho', (tester) async {
    await tester.pumpWidget(
      _page(_Repository(), references: _searchReferences()),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Selecionar cliente'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Fechar'));
    await tester.pumpAndSettle();
    expect(find.text('Nenhum cliente selecionado.'), findsOneWidget);

    await tester.ensureVisible(find.text('Adicionar produto'));
    await tester.tap(find.text('Adicionar produto'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Fechar'));
    await tester.pumpAndSettle();
    expect(find.text('Nenhum produto adicionado'), findsOneWidget);
  });

  testWidgets('seletores não causam overflow em largura compacta', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _page(
        _Repository(),
        references: _searchReferences(),
        home: const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(2)),
          child: SalesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final selectClient = find.text('Selecionar cliente');
    await _ensureVisibleAndTap(tester, selectClient);
    expect(find.byType(TextField), findsOneWidget);
    final clientOption = find.text('Cliente Real');
    await _ensureVisibleAndTap(tester, clientOption);
    expect(find.text('Trocar cliente'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _returnToSalesTop(tester);
    final historySegment = _salesSegment('Histórico');
    await _ensureVisibleAndTap(tester, historySegment);
    expect(tester.takeException(), isNull);
    final newSaleSegment = _salesSegment('Nova venda');
    await _ensureVisibleAndTap(tester, newSaleSegment);

    final addProduct = find.text('Adicionar produto');
    await _materializeAndTap(tester, addProduct);
    expect(find.byType(TextField), findsOneWidget);
    final productOption = find.text('Produto Drift');
    await _ensureVisibleAndTap(tester, productOption);

    final increaseQuantity = find.byTooltip('Aumentar quantidade');
    await _ensureVisibleAndTap(tester, increaseQuantity);
    expect(find.text('2'), findsOneWidget);

    final removeProduct = find.byTooltip('Remover produto');
    await _ensureVisibleAndTap(tester, removeProduct);
    expect(find.text('Nenhum produto adicionado'), findsOneWidget);

    await _returnToSalesTop(tester);
    await _materializeAndTap(tester, addProduct);
    final productForRegistration = find.text('Produto Drift');
    await _ensureVisibleAndTap(tester, productForRegistration);

    final registerSale = find.text('Registrar venda');
    await _ensureVisibleAndTap(tester, registerSale);
    expect(find.textContaining('registrada localmente'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('permanece sem overflow em largura compacta e texto ampliado', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _page(
        _Repository(),
        home: const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(2)),
          child: SalesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('desabilita registro e edição enquanto a venda é salva', (
    tester,
  ) async {
    final repository = _Repository()..pending = Completer<String>();
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      _page(
        repository,
        home: const MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(2)),
          child: SalesPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await _ensureVisibleAndTap(tester, find.text('Selecionar cliente'));
    await _ensureVisibleAndTap(tester, find.text('Cliente Real'));
    await _materializeAndTap(tester, find.text('Adicionar produto'));
    await _ensureVisibleAndTap(tester, find.text('Produto Drift').last);
    await _materializeAndTap(tester, find.text('Registrar venda'));

    final progress = find.text('Registrando venda…');
    expect(progress, findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.ancestor(of: progress, matching: find.byType(FilledButton)).first,
    );
    expect(button.onPressed, isNull);
    expect(repository.calls, 1);
    expect(tester.takeException(), isNull);
    repository.pending!.complete('11111111-2222-4333-8444-555555555555');
    await tester.pumpAndSettle();
    expect(find.textContaining('registrada localmente'), findsOneWidget);
  });

  testWidgets('bloqueia formulário sem feature ou permissão', (tester) async {
    await tester.pumpWidget(_page(_Repository(), allowed: false));
    await tester.pumpAndSettle();
    expect(find.text('Vendas indisponíveis'), findsOneWidget);
    expect(find.text('Selecionar cliente'), findsNothing);
  });
}

Finder _salesSegment(String label) => find.byKey(
  ValueKey('sales-segment-${label == 'Nova venda' ? 'new' : 'history'}'),
);

const _salesPageScrollKey = ValueKey('sales-page-scroll');

Future<void> _returnToSalesTop(WidgetTester tester) async {
  final salesList = find.byKey(_salesPageScrollKey);
  expect(salesList, findsOneWidget);
  await tester.drag(salesList, const Offset(0, 1200));
  await tester.pumpAndSettle();
}

Future<void> _ensureVisibleAndTap(WidgetTester tester, Finder target) async {
  expect(target, findsOneWidget);
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _materializeAndTap(WidgetTester tester, Finder target) async {
  if (target.evaluate().isNotEmpty) {
    await _ensureVisibleAndTap(tester, target);
    return;
  }

  expect(target, findsNothing);
  final scrollable = find.descendant(
    of: find.byKey(_salesPageScrollKey),
    matching: find.byType(Scrollable),
  );
  expect(scrollable, findsOneWidget);
  await tester.scrollUntilVisible(target, 100, scrollable: scrollable);
  await _ensureVisibleAndTap(tester, target);
}

Widget _page(
  _Repository repository, {
  bool allowed = true,
  SalesDraftSeed? references,
  List<PersistedSaleSummary> persistedSales = const [],
  Widget home = const SalesPage(),
}) {
  final useCase = RegisterSaleUseCase(
    repository: repository,
    idGenerator: () => '11111111-2222-4333-8444-555555555555',
    clock: () => DateTime(2026, 9, 11, 9),
  );
  return ProviderScope(
    overrides: [
      shellProfileProvider.overrideWithValue(_profile(allowed: allowed)),
      salesDraftSeedProvider.overrideWith(
        (ref) => Stream.value(
          references ??
              SalesDraftSeed(
                clients: const [
                  SaleClientOption(
                    id: '201',
                    name: 'Cliente Real',
                    code: 'CLI-201',
                    city: 'Belém - PA',
                  ),
                ],
                products: const [
                  SaleProductOption(
                    id: '101',
                    name: 'Produto Drift',
                    sku: 'SKU-101',
                    price: null,
                  ),
                ],
              ),
        ),
      ),
      persistedSalesProvider.overrideWith(
        (ref) => Stream.value(persistedSales),
      ),
      registerSaleUseCaseProvider.overrideWithValue(useCase),
      salesTimeZoneProvider.overrideWithValue('America/Belem'),
      contextSyncEngineProvider.overrideWithValue(null),
    ],
    child: MaterialApp(theme: AppTheme.light, home: home),
  );
}

SalesDraftSeed _searchReferences() => SalesDraftSeed(
  clients: const [
    SaleClientOption(
      id: '201',
      name: 'Cliente Real',
      code: 'CLI-201',
      city: 'Belém - PA',
    ),
    SaleClientOption(
      id: '202',
      name: 'Cliente Exemplo',
      code: 'CLI-202',
      city: 'Campinas - SP',
    ),
  ],
  products: const [
    SaleProductOption(
      id: '101',
      name: 'Produto Drift',
      sku: 'SKU-101',
      price: 29,
    ),
    SaleProductOption(
      id: '102',
      name: 'Produto Exemplo',
      sku: 'SKU-102',
      price: null,
    ),
  ],
);

ShellProfile _profile({bool allowed = true}) => ShellProfile(
  userName: 'Maria',
  userEmail: 'maria@example.test',
  tenantName: 'Arara',
  tenantSlug: 'arara',
  features: allowed ? const {'sales'} : const {'catalog'},
  permissions: {'sales_create': allowed, 'view_financial_metrics': false},
);

class _Repository implements SalesRepository {
  SaleDraft? draft;
  int calls = 0;
  Completer<String>? pending;
  @override
  Future<String> register({
    required String localSaleId,
    required String clientRequestId,
    required SaleDraft draft,
    required DateTime createdAt,
  }) async {
    calls++;
    this.draft = draft;
    final operation = pending;
    return operation == null ? localSaleId : await operation.future;
  }
}
