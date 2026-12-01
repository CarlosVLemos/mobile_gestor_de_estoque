import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestor_de_estoque/core/database/local_context.dart';
import 'package:gestor_de_estoque/core/sync/sync_collection.dart';
import 'package:gestor_de_estoque/core/sync/sync_engine.dart';
import 'package:gestor_de_estoque/core/sync/sync_exception.dart';
import 'package:gestor_de_estoque/core/sync/sync_lease.dart';
import 'package:gestor_de_estoque/core/sync/sync_lock.dart';
import 'package:gestor_de_estoque/core/sync/sync_state.dart';
import 'package:gestor_de_estoque/core/sync/outbox_drainer.dart';

class _Page implements SyncPage {
  const _Page(this.checkpoint, {this.hasMore = false});
  @override
  final SyncCheckpoint checkpoint;
  @override
  final bool hasMore;
}

class _Collection implements SyncCollection, CancellableSyncCollection {
  _Collection(this.name);
  @override
  final String name;
  SyncCheckpoint saved = const SyncCheckpoint();
  int commits = 0;
  bool failCommit = false;
  bool failAfterFirstPage = false;
  bool requestCancelled = false;
  Completer<void>? fetchGate;

  @override
  Future<SyncCheckpoint> readCheckpoint() async => saved;

  @override
  Future<SyncPage> fetchPage(SyncCheckpoint checkpoint) async {
    await fetchGate?.future;
    if (failAfterFirstPage && checkpoint.cursor != null) {
      throw StateError('second page unavailable');
    }
    return _Page(
      const SyncCheckpoint(cursor: 'opaque-next', isBootstrapped: true),
      hasMore: failAfterFirstPage,
    );
  }

  @override
  Future<void> commitPage(SyncPage page) async {
    if (failCommit) throw StateError('write failed');
    saved = page.checkpoint;
    commits++;
  }

  @override
  void cancelPendingRequest() => requestCancelled = true;
}

class _LeaseStore implements SyncLeaseStore {
  _LeaseStore(this.lease);
  final _Lease lease;
  bool busy = false;
  @override
  Future<SyncLease?> tryAcquire() async => busy ? null : lease;
}

class _Lease implements SyncLease {
  int renewals = 0;
  int releases = 0;
  int protectedWrites = 0;
  bool lost = false;
  bool failRelease = false;
  int? blockRenewalNumber;
  Completer<void>? renewGate;
  Completer<void>? renewalBlocked;

  void _check() {
    if (lost) throw const SyncLeaseLost();
  }

  @override
  Future<void> renew() async {
    renewals++;
    if (renewals == blockRenewalNumber) {
      renewalBlocked?.complete();
      await renewGate?.future;
    }
    _check();
  }

  @override
  Future<void> protect(Future<void> Function() write) async {
    _check();
    protectedWrites++;
    await write();
    _check();
  }

  @override
  Future<void> release() async {
    releases++;
    if (failRelease) throw StateError('release failed');
  }
}

class _Outbox implements OutboxDrainer {
  int drains = 0;
  bool cancelled = false;
  Completer<void>? requestGate;

  @override
  Future<void> drain({required OutboxWriteGuard protect}) async {
    drains++;
    await protect(() async {});
    await requestGate?.future;
  }

  @override
  void cancel() {
    cancelled = true;
    final gate = requestGate;
    if (gate != null && !gate.isCompleted) gate.complete();
  }
}

void main() {
  const context = LocalContext(userId: 'u', tenantId: 't');
  late _Collection collection;
  late _Lease lease;
  late SyncLock lock;
  late SyncEngine engine;

  setUp(() {
    collection = _Collection('products');
    lease = _Lease();
    lock = SyncLock();
    engine = SyncEngine(
      context: context,
      collections: [collection],
      lock: lock,
      leaseStore: _LeaseStore(lease),
    );
  });

  test('mutex shared blocks a second run and finally releases it', () async {
    collection.fetchGate = Completer<void>();
    final running = engine.sync();
    final second = SyncEngine(
      context: context,
      collections: [collection],
      lock: lock,
      leaseStore: _LeaseStore(lease),
    );
    expect(await second.sync(), SyncOutcome.busy);
    collection.fetchGate!.complete();
    expect(await running, SyncOutcome.succeeded);
    expect(lease.releases, 1);
    expect(await second.sync(), SyncOutcome.succeeded);
  });

  test('drena outbox sob o mesmo lease antes das coleções', () async {
    final outbox = _Outbox();
    engine = SyncEngine(
      context: context,
      collections: [collection],
      lock: lock,
      leaseStore: _LeaseStore(lease),
      outboxDrainer: outbox,
    );

    expect(await engine.sync(), SyncOutcome.succeeded);
    expect(outbox.drains, 1);
    expect(lease.protectedWrites, greaterThanOrEqualTo(2));
    expect(collection.commits, 1);
  });

  test('stop cancela request da outbox e aguarda ponto seguro', () async {
    final outbox = _Outbox()..requestGate = Completer<void>();
    engine = SyncEngine(
      context: context,
      collections: [collection],
      lock: lock,
      leaseStore: _LeaseStore(lease),
      outboxDrainer: outbox,
    );

    final running = engine.sync();
    await Future<void>.delayed(Duration.zero);
    await engine.stop(context);

    expect(outbox.cancelled, isTrue);
    expect(await running, SyncOutcome.cancelled);
    expect(engine.isStopped, isTrue);
    expect(collection.commits, 0);
  });

  test('commit failure keeps the last safe checkpoint and releases lease', () async {
    collection.failCommit = true;
    expect(await engine.sync(), SyncOutcome.failed);
    expect(collection.saved.cursor, isNull);
    expect(lease.releases, 1);
  });

  test('a failed later page preserves the number of committed pages', () async {
    collection.failAfterFirstPage = true;

    expect(await engine.sync(), SyncOutcome.failed);
    expect(collection.commits, 1);
    expect(engine.state.completedPages, 1);
    expect(collection.saved.cursor, 'opaque-next');
  });

  test('cancellation while fetching prevents commit and releases lease', () async {
    collection.fetchGate = Completer<void>();
    final running = engine.sync();
    await Future<void>.delayed(Duration.zero);
    engine.cancel();
    collection.fetchGate!.complete();
    expect(await running, SyncOutcome.cancelled);
    expect(collection.commits, 0);
    expect(collection.requestCancelled, isTrue);
    expect(lease.releases, 1);
  });

  test('lost ownership after fetch aborts before local page persistence', () async {
    collection.fetchGate = Completer<void>();
    final running = engine.sync();
    await Future<void>.delayed(Duration.zero);
    lease.lost = true;
    collection.fetchGate!.complete();
    expect(await running, SyncOutcome.failed);
    expect(collection.commits, 0);
    expect(engine.state.failureKind, SyncFailureKind.ownershipLost);
  });

  test('heartbeat renews while a fetch is pending', () async {
    collection.fetchGate = Completer<void>();
    engine = SyncEngine(
      context: context,
      collections: [collection],
      lock: lock,
      leaseStore: _LeaseStore(lease),
      heartbeatInterval: const Duration(milliseconds: 1),
    );
    final running = engine.sync();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(lease.renewals, greaterThan(1));
    collection.fetchGate!.complete();
    expect(await running, SyncOutcome.succeeded);
  });

  test('persistent lease busy does not emit failure or throttle resume', () async {
    final store = _LeaseStore(lease)..busy = true;
    engine = SyncEngine(
      context: context,
      collections: [collection],
      lock: lock,
      leaseStore: store,
    );

    expect(await engine.sync(), SyncOutcome.busy);
    expect(engine.state.status, SyncStatus.idle);

    store.busy = false;
    expect(await engine.sync(trigger: SyncTrigger.resumed), SyncOutcome.succeeded);
  });

  test('resumed respects cooldown while manual refresh bypasses it', () async {
    var now = DateTime.utc(2026, 9, 9, 12);
    engine = SyncEngine(
      context: context,
      collections: [collection],
      lock: lock,
      leaseStore: _LeaseStore(lease),
      now: () => now,
      resumeCooldown: const Duration(minutes: 5),
    );

    expect(
      await engine.sync(trigger: SyncTrigger.startup),
      SyncOutcome.succeeded,
    );
    now = now.add(const Duration(minutes: 1));
    expect(
      await engine.sync(trigger: SyncTrigger.resumed),
      SyncOutcome.throttled,
    );
    expect(await engine.sync(), SyncOutcome.succeeded);
    expect(collection.commits, 2);
  });

  test('stop waits for an in-flight heartbeat before releasing lease', () async {
    collection.fetchGate = Completer<void>();
    lease
      ..blockRenewalNumber = 2
      ..renewGate = Completer<void>()
      ..renewalBlocked = Completer<void>();
    engine = SyncEngine(
      context: context,
      collections: [collection],
      lock: lock,
      leaseStore: _LeaseStore(lease),
      heartbeatInterval: const Duration(milliseconds: 1),
      stopTimeout: const Duration(milliseconds: 5),
    );

    final running = engine.sync();
    await lease.renewalBlocked!.future;
    final stopping = engine.stop(context);
    collection.fetchGate!.complete();

    await expectLater(stopping, throwsA(isA<SyncStopTimeoutException>()));
    expect(lease.releases, 0);
    expect(engine.isStopping, isTrue);

    lease.renewGate!.complete();
    expect(await running, SyncOutcome.cancelled);
    await engine.stop(context);
    expect(lease.releases, 1);
    expect(engine.isStopped, isTrue);
  });

  test('stop blocks new runs, cancels active work, and waits for safe point', () async {
    collection.fetchGate = Completer<void>();
    final running = engine.sync();
    await Future<void>.delayed(Duration.zero);
    final stopping = engine.stop(context);
    expect(await engine.sync(), SyncOutcome.stopped);
    collection.fetchGate!.complete();
    expect(await running, SyncOutcome.cancelled);
    await stopping;
    expect(engine.isStopped, isTrue);
  });

  test('stop timeout keeps the context stopping for a recoverable retry', () async {
    collection.fetchGate = Completer<void>();
    engine = SyncEngine(
      context: context,
      collections: [collection],
      lock: lock,
      leaseStore: _LeaseStore(lease),
      stopTimeout: const Duration(milliseconds: 1),
    );
    final running = engine.sync();
    await Future<void>.delayed(Duration.zero);
    await expectLater(engine.stop(context), throwsA(isA<SyncStopTimeoutException>()));
    expect(engine.isStopping, isTrue);
    expect(engine.isStopped, isFalse);
    collection.fetchGate!.complete();
    await running;
    await engine.stop(context);
    expect(engine.isStopped, isTrue);
  });
}
