import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/composition/local_context_composition.dart';
import '../../../../app/shell/shell_profile.dart';
import '../../../../app/theme/app_decorations.dart';
import '../../../../app/theme/app_icons.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../shared/formatters/app_currency_formatter.dart';
import '../../../../shared/formatters/app_date_formatter.dart';
import '../../../../shared/widgets/app_segmented_control.dart';
import '../../../../shared/widgets/empty_state_card.dart';
import '../../../../shared/widgets/failure_state_card.dart';
import '../../../../shared/widgets/operational_top_bar.dart';
import '../../../../shared/widgets/restricted_info_card.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../domain/entities/sale_reference_data.dart';
import '../../domain/entities/sale_sync.dart';
import '../../sales_providers.dart';
import '../controllers/sales_controller.dart';
import '../state/sale_error_messages.dart';
import '../state/sales_state.dart';

class SalesPage extends ConsumerStatefulWidget {
  const SalesPage({super.key});

  @override
  ConsumerState<SalesPage> createState() => _SalesPageState();
}

class _SalesPageState extends ConsumerState<SalesPage> {
  bool _showHistory = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(salesControllerProvider);
    final controller = ref.read(salesControllerProvider.notifier);
    final persistedSales = ref.watch(persistedSalesProvider);
    final shellProfile = ref.watch(shellProfileProvider);
    final permissions = shellProfile.permissions;
    final features = shellProfile.features;
    final canCreateSales = permissions['sales_create'] ?? false;
    final canViewFinancial = permissions['view_financial_metrics'] ?? false;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: const OperationalTopBar(title: 'Vendas'),
      body: ListView(
        key: const ValueKey('sales-page-scroll'),
        padding: AppSpacing.screenPadding,
        children: [
          if (!features.contains('sales') || !canCreateSales)
            const RestrictedInfoCard(
              title: 'Vendas indisponíveis',
              message: 'Seu perfil ainda não pode registrar vendas no app.',
            )
          else ...[
            AppSegmentedControl<bool>(
              semanticLabel: 'Área de vendas',
              segments: const [
                AppSegment(
                  value: false,
                  label: 'Nova venda',
                  key: ValueKey('sales-segment-new'),
                ),
                AppSegment(
                  value: true,
                  label: 'Histórico',
                  key: ValueKey('sales-segment-history'),
                ),
              ],
              selected: _showHistory,
              onSelected: (value) => setState(() => _showHistory = value),
            ),
            const SizedBox(height: AppSpacing.sectionGap),
            if (!_showHistory) ...[
              const SectionHeader(
                title: 'Venda em andamento',
                subtitle: 'Selecione o cliente e busque os produtos da venda.',
              ),
              const SizedBox(height: AppSpacing.md),
              if (state.referenceFailure != null) ...[
                FailureStateCard(
                  title: 'Vendas indisponíveis',
                  message: state.referenceFailure!,
                ),
                const SizedBox(height: AppSpacing.sectionGap),
              ],
              IgnorePointer(
                ignoring: state.isSubmissionBlocked,
                child: _ClientCard(
                  selectedClient: state.selectedClient,
                  onSelect: () => _showClientPicker(context, state, controller),
                ),
              ),
              const SizedBox(height: AppSpacing.sectionGap),
              SectionHeader(
                title: 'Produtos da venda',
                action: TextButton.icon(
                  onPressed: state.isSubmissionBlocked
                      ? null
                      : () => _showProductPicker(context, state, controller),
                  icon: const Icon(AppIcons.products, size: 18),
                  label: const Text('Adicionar produto'),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              if (state.cartItems.isEmpty)
                const EmptyStateCard(
                  title: 'Nenhum produto adicionado',
                  message: 'Busque um produto para começar esta venda.',
                )
              else
                IgnorePointer(
                  ignoring: state.isSubmissionBlocked,
                  child: _CartItemsCard(
                    items: state.cartItems.values.toList(growable: false),
                    canViewFinancial: canViewFinancial,
                    onIncrement: controller.incrementQuantity,
                    onDecrement: controller.decrementQuantity,
                    onRemove: controller.removeItem,
                  ),
                ),
              const SizedBox(height: AppSpacing.sectionGap),
              _SummaryCard(
                state: state,
                canViewFinancial: canViewFinancial,
                onRegister: state.canRegister
                    ? () async {
                        final revision = controller.revision;
                        try {
                          final saleId = await controller.registerSale();
                          if (!context.mounted ||
                              !controller.isCurrentRevision(revision)) {
                            return;
                          }
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Venda ${saleId.substring(0, 8)} registrada localmente.',
                              ),
                            ),
                          );
                        } catch (error) {
                          if (!context.mounted ||
                              !controller.isCurrentRevision(revision)) {
                            return;
                          }
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                SaleErrorMessages.registration(error),
                              ),
                            ),
                          );
                        }
                      }
                    : null,
              ),
              if (state.submissionStatus == SaleSubmissionStatus.uncertain)
                TextButton(
                  onPressed: () async {
                    final revision = controller.revision;
                    final result = await controller.reconcileSubmission();
                    if (!context.mounted ||
                        !controller.isCurrentRevision(revision)) {
                      return;
                    }
                    final message = result == null
                        ? 'Ainda não foi possível verificar o registro.'
                        : result
                        ? 'Venda registrada neste dispositivo.'
                        : 'Registro não encontrado. Você pode tentar novamente.';
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(message)));
                  },
                  child: const Text('Verificar registro'),
                ),
            ],
            const SizedBox(height: AppSpacing.sectionGap),
            if (_showHistory)
              persistedSales.when(
                data: (sales) => _PersistedSalesSection(
                  key: ValueKey(ref.watch(activeSyncContextProvider)),
                  sales: sales,
                  canViewFinancial: canViewFinancial,
                  onAccept: controller.acceptProposal,
                ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => const FailureStateCard(
                  title: 'Histórico indisponível',
                  message: 'Não foi possível ler as vendas persistidas.',
                ),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _showClientPicker(
    BuildContext context,
    SalesState state,
    SalesController controller,
  ) async {
    final initialContext = ref.read(activeSyncContextProvider);
    final initialRevision = controller.revision;
    if (state.clients.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nenhum cliente sincronizado neste dispositivo.'),
        ),
      );
      return;
    }
    final selected = await showModalBottomSheet<SaleClientOption>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _SearchablePickerSheet<SaleClientOption>(
        title: 'Selecionar cliente',
        searchHint: 'Buscar por nome, código ou cidade',
        emptyMessage: 'Nenhum cliente encontrado para essa busca.',
        items: state.clients,
        matches: (client, query) =>
            client.name.toLowerCase().contains(query) ||
            client.code.toLowerCase().contains(query) ||
            client.city.toLowerCase().contains(query),
        itemBuilder: (context, client, onSelect) => DecoratedBox(
          decoration: AppDecorations.card(context),
          child: Material(
            color: Colors.transparent,
            child: ListTile(
              title: Text(client.name),
              subtitle: Text('${client.code} • ${client.city}'),
              onTap: onSelect,
            ),
          ),
        ),
      ),
    );

    if (selected != null &&
        context.mounted &&
        controller.isCurrentRevision(initialRevision) &&
        ref.read(activeSyncContextProvider) == initialContext) {
      controller.selectClient(selected);
    }
  }

  Future<void> _showProductPicker(
    BuildContext context,
    SalesState state,
    SalesController controller,
  ) async {
    final initialContext = ref.read(activeSyncContextProvider);
    final initialRevision = controller.revision;
    final selected = await showModalBottomSheet<SaleProductOption>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => _SearchablePickerSheet<SaleProductOption>(
        title: 'Adicionar produto',
        searchHint: 'Buscar por nome ou SKU',
        emptyMessage: state.products.isEmpty
            ? 'Nenhum produto disponível para venda.'
            : 'Nenhum produto encontrado para essa busca.',
        items: state.products,
        matches: (product, query) =>
            product.name.toLowerCase().contains(query) ||
            product.sku.toLowerCase().contains(query),
        itemBuilder: (context, product, onSelect) => DecoratedBox(
          decoration: AppDecorations.card(context),
          child: Material(
            color: Colors.transparent,
            child: ListTile(
              title: Text(product.name),
              subtitle: Text(product.sku),
              trailing: product.price == null
                  ? const Text('Preço restrito')
                  : Text(AppCurrencyFormatter.format(product.price!)),
              onTap: onSelect,
            ),
          ),
        ),
      ),
    );

    if (selected != null &&
        context.mounted &&
        controller.isCurrentRevision(initialRevision) &&
        ref.read(activeSyncContextProvider) == initialContext) {
      controller.addProduct(selected);
    }
  }
}

class _SearchablePickerSheet<T> extends StatefulWidget {
  const _SearchablePickerSheet({
    required this.title,
    required this.searchHint,
    required this.emptyMessage,
    required this.items,
    required this.matches,
    required this.itemBuilder,
  });

  final String title;
  final String searchHint;
  final String emptyMessage;
  final List<T> items;
  final bool Function(T item, String query) matches;
  final Widget Function(BuildContext context, T item, VoidCallback onSelect)
  itemBuilder;

  @override
  State<_SearchablePickerSheet<T>> createState() =>
      _SearchablePickerSheetState<T>();
}

class _SearchablePickerSheetState<T> extends State<_SearchablePickerSheet<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final results = widget.items
        .where((item) => widget.matches(item, _query))
        .toList(growable: false);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: FractionallySizedBox(
        heightFactor: 0.85,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar',
                    icon: const Icon(AppIcons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              TextField(
                autofocus: true,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: widget.searchHint,
                  prefixIcon: const Icon(AppIcons.search),
                  border: const OutlineInputBorder(),
                ),
                onChanged: (value) => setState(() {
                  _query = value.trim().toLowerCase();
                }),
              ),
              const SizedBox(height: AppSpacing.md),
              Expanded(
                child: results.isEmpty
                    ? Center(
                        child: Text(
                          widget.emptyMessage,
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        itemCount: results.length,
                        separatorBuilder: (_, _) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (context, index) {
                          final item = results[index];
                          return widget.itemBuilder(
                            context,
                            item,
                            () => Navigator.of(context).pop(item),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClientCard extends StatelessWidget {
  const _ClientCard({required this.selectedClient, required this.onSelect});

  final SaleClientOption? selectedClient;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: AppDecorations.card(context),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(title: 'Cliente'),
            const SizedBox(height: AppSpacing.md),
            if (selectedClient == null)
              Text(
                'Nenhum cliente selecionado.',
                style: Theme.of(context).textTheme.bodyMedium,
              )
            else ...[
              Text(
                selectedClient!.name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text('${selectedClient!.code} • ${selectedClient!.city}'),
            ],
            const SizedBox(height: AppSpacing.md),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonal(
                onPressed: onSelect,
                child: Text(
                  selectedClient == null
                      ? 'Selecionar cliente'
                      : 'Trocar cliente',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartItemsCard extends StatelessWidget {
  const _CartItemsCard({
    required this.items,
    required this.canViewFinancial,
    required this.onIncrement,
    required this.onDecrement,
    required this.onRemove,
  });

  final List<SaleCartItem> items;
  final bool canViewFinancial;
  final ValueChanged<String> onIncrement;
  final ValueChanged<String> onDecrement;
  final ValueChanged<String> onRemove;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: AppDecorations.card(context),
      child: Column(
        children: [
          for (var index = 0; index < items.length; index++) ...[
            if (index > 0) const Divider(height: 1, indent: 16, endIndent: 16),
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              items[index].name,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(items[index].sku),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remover produto',
                        icon: const Icon(AppIcons.removeItem),
                        onPressed: () => onRemove(items[index].productId),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Diminuir quantidade',
                            icon: const Icon(AppIcons.decreaseQuantity),
                            onPressed: () =>
                                onDecrement(items[index].productId),
                          ),
                          Text('${items[index].quantity}'),
                          IconButton(
                            tooltip: 'Aumentar quantidade',
                            icon: const Icon(AppIcons.increaseQuantity),
                            onPressed: () =>
                                onIncrement(items[index].productId),
                          ),
                        ],
                      ),
                      if (canViewFinancial)
                        _ItemValues(
                          unitPriceLabel: _unitPriceLabel(
                            items[index].unitPrice,
                          ),
                          subtotalLabel: _subtotalLabel(items[index].subtotal),
                        )
                      else
                        const StatusBadge(
                          label: 'Financeiro restrito',
                          tone: AppStatusTone.restricted,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _unitPriceLabel(double? unitPrice) {
    if (unitPrice == null) {
      return 'Preço pendente';
    }
    return 'Unitário ${AppCurrencyFormatter.format(unitPrice)}';
  }

  String _subtotalLabel(double? subtotal) {
    if (subtotal == null) {
      return 'Subtotal pendente';
    }
    return 'Subtotal ${AppCurrencyFormatter.format(subtotal)}';
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.state,
    required this.canViewFinancial,
    required this.onRegister,
  });

  final SalesState state;
  final bool canViewFinancial;
  final VoidCallback? onRegister;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: AppDecorations.card(context),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SectionHeader(
              title: 'Resumo da venda',
              subtitle: 'Revise os itens antes de registrar.',
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              _totalLabel(),
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'A venda será registrada neste dispositivo e seguirá para processamento.',
            ),
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onRegister,
                child: Text(
                  state.submissionStatus == SaleSubmissionStatus.registering
                      ? 'Registrando venda…'
                      : 'Registrar venda',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _totalLabel() {
    if (!canViewFinancial) {
      return 'Financeiro restrito';
    }

    if (state.cartItems.isEmpty) {
      return 'Total R\$ 0,00';
    }

    if (state.hasPendingPrice) {
      return 'Total com preço pendente';
    }

    final total = state.cartItems.values.fold<double>(
      0,
      (sum, item) => sum + (item.subtotal ?? 0),
    );
    return 'Total ${AppCurrencyFormatter.format(total)}';
  }
}

class _PersistedSalesSection extends StatefulWidget {
  const _PersistedSalesSection({
    super.key,
    required this.sales,
    required this.canViewFinancial,
    required this.onAccept,
  });

  final List<PersistedSaleSummary> sales;
  final bool canViewFinancial;
  final Future<void> Function(String, int) onAccept;

  @override
  State<_PersistedSalesSection> createState() => _PersistedSalesSectionState();
}

class _PersistedSalesSectionState extends State<_PersistedSalesSection> {
  static const _pageSize = 20;
  final _searchController = TextEditingController();
  int _visibleCount = _pageSize;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.sales.isEmpty) {
      return const EmptyStateCard(
        title: 'Nenhuma venda registrada ainda',
        message: 'As vendas criadas aparecerão aqui.',
      );
    }
    final search = _searchController.text.trim().toLowerCase();
    final matches = widget.sales.where((sale) {
      return sale.clientName.toLowerCase().contains(search) ||
          sale.localSaleId.toLowerCase().contains(search);
    });
    final visible = matches.take(_visibleCount + 1).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Histórico de vendas'),
        const SizedBox(height: AppSpacing.md),
        TextField(
          controller: _searchController,
          decoration: const InputDecoration(
            labelText: 'Buscar no histórico local',
            hintText: 'Cliente ou ID da venda',
            prefixIcon: Icon(AppIcons.search),
          ),
          onChanged: (_) => setState(() {
            _visibleCount = _pageSize;
          }),
        ),
        const SizedBox(height: AppSpacing.md),
        if (visible.isEmpty)
          const EmptyStateCard(
            title: 'Nenhuma venda encontrada',
            message: 'Tente outro cliente ou ID.',
          ),
        for (final sale in visible.take(_visibleCount)) ...[
          DecoratedBox(
            decoration: AppDecorations.card(context),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: AppSpacing.md,
                    runSpacing: AppSpacing.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(sale.clientName),
                      _SaleStatusBadge(sale.status),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    '${AppDateFormatter.date(sale.createdAt)} • '
                    '${AppDateFormatter.time(sale.createdAt)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text('${sale.itemCount} item(ns)'),
                  if (widget.canViewFinancial && sale.totalAmount != null)
                    Text(AppCurrencyFormatter.format(sale.totalAmount!)),
                  if (sale.proposalJson != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    const Text('Revisão necessária'),
                  ],
                  if (sale.status == SaleSyncStatus.requiresAcceptance) ...[
                    const SizedBox(height: AppSpacing.md),
                    FilledButton.tonal(
                      onPressed: () async {
                        try {
                          await widget.onAccept(
                            sale.localSaleId,
                            sale.proposalRevision,
                          );
                        } catch (_) {
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(SaleErrorMessages.acceptance),
                            ),
                          );
                        }
                      },
                      child: const Text('Aceitar proposta'),
                    ),
                  ],
                  if (sale.lastError != null)
                    const Text('Não foi possível concluir esta operação.'),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
        if (visible.length > _visibleCount)
          OutlinedButton(
            onPressed: () => setState(() => _visibleCount += _pageSize),
            child: const Text('Ver mais vendas'),
          ),
      ],
    );
  }
}

class _SaleStatusBadge extends StatelessWidget {
  const _SaleStatusBadge(this.status);
  final SaleSyncStatus status;

  @override
  Widget build(BuildContext context) => switch (status) {
    SaleSyncStatus.pending => const StatusBadge(
      label: 'Pendente',
      tone: AppStatusTone.warning,
    ),
    SaleSyncStatus.syncing => const StatusBadge(
      label: 'Sincronizando',
      tone: AppStatusTone.warning,
    ),
    SaleSyncStatus.confirmed => const StatusBadge(
      label: 'Confirmada',
      tone: AppStatusTone.success,
    ),
    SaleSyncStatus.failedRetryable => const StatusBadge(
      label: 'Falha temporária',
      tone: AppStatusTone.warning,
    ),
    SaleSyncStatus.failedPermanent => const StatusBadge(
      label: 'Falha permanente',
      tone: AppStatusTone.error,
    ),
    SaleSyncStatus.requiresAcceptance => const StatusBadge(
      label: 'Revisão necessária',
      tone: AppStatusTone.restricted,
    ),
    SaleSyncStatus.cancelled => const StatusBadge(
      label: 'Cancelada',
      tone: AppStatusTone.restricted,
    ),
  };
}

class _ItemValues extends StatelessWidget {
  const _ItemValues({
    required this.unitPriceLabel,
    required this.subtotalLabel,
  });

  final String unitPriceLabel;
  final String subtotalLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(unitPriceLabel, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: AppSpacing.xxs),
        Text(subtotalLabel, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
