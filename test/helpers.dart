import 'dart:async';

import 'package:clock/clock.dart';
import 'package:drift/drift.dart' show QueryExecutor;
import 'package:drift/native.dart';
import 'package:sahai/actions/node_actions.dart';
import 'package:sahai/app/app_platform.dart';
import 'package:sahai/app/speech_input.dart';
import 'package:sahai/data/database.dart';
import 'package:sahai/notifications/reminders.dart';

/// A clock tests can move forward. Starts at the AT sheet's reference time:
/// Tuesday, Nov 3, 2026, 3:00 PM UTC.
class TestClock {
  TestClock([DateTime? start]) : now = start ?? DateTime.utc(2026, 11, 3, 15);

  DateTime now;

  Clock get clock => Clock(() => now);

  void advance(Duration by) => now = now.add(by);
}

/// Ids that read well in failures: id-1, id-2, ...
String Function() sequentialIds() {
  var next = 0;
  return () => 'id-${++next}';
}

/// Stands in for Android's side of About and Send feedback.
/// A pretend on-device recogniser (M10, E-026): tests say what it hears.
class FakeSpeechInput implements SpeechInput {
  /// Whether the phone has an on-device recogniser.
  bool isAvailable = false;

  /// Whether the user allows the microphone.
  bool allowed = true;
  final hintsGiven = <List<String>>[];
  var listening = false;
  final _events = StreamController<SpeechEvent>.broadcast();

  /// Sends [event] as if the recogniser said it.
  void hear(SpeechEvent event) {
    if (event is SpeechFinal || event is SpeechFailed) listening = false;
    _events.add(event);
  }

  @override
  Future<bool> available() async => isAvailable;

  @override
  Future<bool> start({List<String> hints = const []}) async {
    hintsGiven.add(hints);
    listening = allowed;
    return allowed;
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> cancel() async => listening = false;

  @override
  Stream<SpeechEvent> get events => _events.stream;
}

class FakeAppPlatform implements AppPlatform {
  String? installedVersion = '0.7.0';

  /// Whether the phone has an email app.
  bool hasEmailApp = true;
  final feedbackDrafts = <({String address, String subject})>[];

  @override
  Future<String?> version() async => installedVersion;

  @override
  Future<bool> sendFeedback({
    required String address,
    required String subject,
  }) async {
    if (!hasEmailApp) return false;
    feedbackDrafts.add((address: address, subject: subject));
    return true;
  }
}

/// Stands in for the phone's notifications and records what the app asks.
class FakeReminders implements Reminders {
  void Function(String? nodeId)? onOpen;
  var initCalls = 0;
  var permissionRequests = 0;
  var exactAlarmRequests = 0;
  List<ReminderMessage> scheduled = const [];
  bool? lastExact;
  var replaceCalls = 0;

  /// What Android hasn't delivered yet. A test sets this to leave a reminder
  /// late; [replaceAll] cancels them, as on the phone.
  List<DateTime> undeliveredTimes = const [];
  final shownNow = <ReminderMessage>[];

  @override
  Future<void> init(void Function(String? nodeId) onOpen) async {
    initCalls++;
    this.onOpen = onOpen;
  }

  @override
  Future<void> replaceAll(
    List<ReminderMessage> messages, {
    required bool exact,
  }) async {
    replaceCalls++;
    scheduled = messages;
    undeliveredTimes = [for (final m in messages) m.at];
    lastExact = exact;
  }

  @override
  Future<List<DateTime>> undelivered() async => undeliveredTimes;

  @override
  Future<void> showNow(List<ReminderMessage> messages) async =>
      shownNow.addAll(messages);

  @override
  Future<void> askPermission() async => permissionRequests++;

  @override
  Future<void> askExactAlarms() async => exactAlarmRequests++;

  /// Acts as if the user tapped a notification.
  void tap(String? nodeId) => onOpen!(nodeId);
}

/// An in-memory database plus actions wired to a test clock.
class TestApp {
  TestApp({QueryExecutor? executor, TestClock? clock, String Function()? ids})
    : clock = clock ?? TestClock() {
    db = SahaiDatabase(
      executor ?? NativeDatabase.memory(),
      clock: this.clock.clock,
    );
    actions = NodeActions(
      db,
      clock: this.clock.clock,
      newId: ids ?? sequentialIds(),
    );
  }

  final TestClock clock;
  final reminders = FakeReminders();
  final platform = FakeAppPlatform();
  final speech = FakeSpeechInput();

  /// A pretend size for Settings' Backup section (AT-112); null reads the
  /// real database, which is 0 bytes in memory.
  int? dataSizeBytes;
  late final SahaiDatabase db;
  late final NodeActions actions;

  var _closed = false;

  /// Closes the database. Safe to call more than once.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await db.close();
  }
}
