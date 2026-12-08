import '../engine/due.dart';
import '../engine/node_type.dart';
import '../engine/recurrence.dart';
import '../engine/scope.dart';
import '../engine/time.dart';

/// Every piece of user-facing text, kept in one place so translations can be
/// added later without rewriting screens (E-006: v1 is English-only).
abstract final class Strings {
  static const appName = 'Sahai';

  // Tabs.
  static const summary = 'Summary';
  static const setAside = 'Set-Aside';
  static const explorer = 'Explorer';
  static const capture = 'Capture';
  static const settings = 'Settings';

  // Explorer.
  static const loadError = "Your items couldn't be loaded.";
  static const emptyTitle = 'Nothing here yet';
  static const emptyBody =
      'Start with an area of your work or life, such as your company or '
      'Personal. Projects and streams go inside it.';
  static const addADomain = 'Add a domain';
  static const addDomainButton = 'Domain';
  static String expand(String title) => 'Expand $title';
  static String collapse(String title) => 'Collapse $title';
  static String actionsFor(String title) => 'Actions for $title';
  static String markDoneTooltip(String title) => 'Mark $title done';
  static String reopenTooltip(String title) => 'Reopen $title';
  static String lockedLabel(String title) => '$title is locked';

  static String typeName(NodeType type) => switch (type) {
    NodeType.domain => 'Domain',
    NodeType.stream => 'Stream',
    NodeType.streamItem => 'Stream item',
    NodeType.project => 'Project',
    NodeType.task => 'Task',
    NodeType.subtask => 'Subtask',
  };

  static String _typeNoun(NodeType type) => switch (type) {
    NodeType.streamItem => 'stream item',
    _ => typeName(type).toLowerCase(),
  };

  /// "1 task", "3 subtasks", "2 items".
  static String count(NodeType type, int n) {
    final noun = switch (type) {
      NodeType.domain => 'domain',
      NodeType.stream => 'stream',
      NodeType.streamItem => 'item',
      NodeType.project => 'project',
      NodeType.task => 'task',
      NodeType.subtask => 'subtask',
    };
    return '$n $noun${n == 1 ? '' : 's'}';
  }

  static String _plural(NodeType type) => switch (type) {
    NodeType.streamItem => 'items',
    _ => '${_typeNoun(type)}s',
  };

  static const done = 'Done';
  static const currentTask = 'Current task';
  static const locked = 'Locked';
  static String lockedUntil(int number) => 'Locked until $number is done';
  static const separator = ' · ';
  static const pathSeparator = ' › ';

  /// What can go inside a node, e.g. "project or stream", "task".
  static String childChoice(Iterable<NodeType> types) =>
      types.map(_typeNoun).join(' or ');

  static String addChild(Iterable<NodeType> types) =>
      'Add ${childChoice(types)}';

  // Add menu (frame 4).
  static String addTo(String title) => 'Add to $title';
  static String typeDescription(NodeType type) => switch (type) {
    NodeType.project => 'An outcome with an end. Its tasks run in order.',
    NodeType.stream => 'An ongoing queue with no end, such as errands.',
    NodeType.domain => 'An area of your work or life.',
    NodeType.task => 'A step. Tasks run in order.',
    NodeType.subtask => 'A single action inside a task.',
    NodeType.streamItem => 'A single action in the stream.',
  };

  // Node actions (frame 6).
  static const edit = 'Edit';
  static const markDone = 'Mark done';
  static const reopen = 'Reopen';

  // Reopen a repeating item's last completion or skip (E-018).
  static const reopenLastCompletion = 'Reopen last completion';
  static const reopenLastSkip = 'Reopen last skip';
  static String reopenDone(String on, String due) => 'Done $on, was due $due';
  static String reopenSkipped(String on, String due) =>
      'Skipped $on, was due $due';
  static String reopenedDue(String due) => 'Reopened. Due $due';
  static String moveToAnother(NodeType parentType) =>
      'Move to another ${_typeNoun(parentType)}…';
  static const moveUp = 'Move up';
  static const moveDown = 'Move down';
  static String reorderChildren(NodeType? parentType) =>
      'Reorder ${_siblingNoun(parentType)}';
  static const delete = 'Delete';

  static String _siblingNoun(NodeType? parentType) => parentType == null
      ? 'domains'
      : parentType.allowedChildren.map(_plural).join(' and ');

  // Create / edit (frame 5).
  static String newNode(NodeType type) => 'New ${_typeNoun(type)}';
  static String editNode(NodeType type) => 'Edit ${_typeNoun(type)}';
  static String inParent(String title) => 'In $title';
  static const save = 'Save';
  static const close = 'Close';
  static const titleLabel = 'Title';
  static const notesLabel = 'Notes (optional)';
  static const notesHint = 'Anything worth remembering';

  // Reorder (frame 7).
  static const doneButton = 'Done';
  static const reorderHint = 'Drag a handle, or use the arrows.';
  static const reorderTasksHint =
      'Tasks run top to bottom. Drag a handle, or use the arrows.';
  static const reorderTasksNote =
      'Moving a task above the current one makes it the new current task.';
  static String moveUpTooltip(String title) => 'Move $title up';
  static String moveDownTooltip(String title) => 'Move $title down';
  static String dragHandle(String title) => 'Drag to reorder $title';

  // Move to (frame 8).
  static String moveNode(NodeType type) => 'Move ${_typeNoun(type)}';
  static String moveHint(NodeType type, NodeType parentType) =>
      'Pick a ${_typeNoun(parentType)} to move it under. Only '
      '${_plural(parentType)} are listed, because a ${_typeNoun(type)} can '
      'only live in a ${_typeNoun(parentType)}.';
  static const whereItIsNow = 'Where it is now';
  static const reopensIfMovedHere = 'Done, moving here reopens it';
  static const cancel = 'Cancel';
  static const moveHere = 'Move here';

  // Delete with Undo (frame 9).
  static String deleted(String title, int under) => under == 0
      ? 'Deleted $title'
      : 'Deleted $title and ${under == 1 ? '1 item' : '$under items'} '
            'under it';
  static const undo = 'Undo';

  // Summary (M2 frames 1–7).
  static const summaryEmptyTitle = 'Nothing to show yet';
  static const summaryEmptyBody =
      'Add a domain and a project in the Explorer. The next step of each '
      'project appears here.';
  static const openExplorer = 'Open Explorer';
  static String allDone(NodeType type, int n) => 'All ${count(type, n)} done';
  static String markDoneToUnlock(String title) => 'Mark done to unlock $title';
  static const noTasksYet = 'No tasks yet';
  static const addATask = 'Add a task';
  static String doneSnack(String title) => 'Done: $title';
  static const openInTree = 'Open in tree';
  static String alsoReopens(List<String> titles) =>
      'Also reopens ${_list(titles)}';

  /// "A", "A and B", "A, B and C".
  static String _list(List<String> items) => items.length <= 1
      ? items.join()
      : '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}';

  // Set aside (M3 frames 1–12).
  static const setAsideTitle = 'Set aside';
  static const changeTime = 'Change time';
  static const whatToSetAside = 'What to set aside';
  static String setAsideTooltip(String title) => 'Set aside $title';

  /// "This subtask", "Its task", "Its domain" (frame 3).
  static String scopeLabel(SetAsideLevel level, NodeType itemType) =>
      switch (level) {
        SetAsideLevel.item => 'This ${_typeNoun(itemType)}',
        SetAsideLevel.task => 'Its task',
        SetAsideLevel.project => 'Its project',
        SetAsideLevel.stream => 'Its stream',
        SetAsideLevel.domain => 'Its domain',
      };
  static String withEverythingInIt(String title) =>
      '$title, with everything in it';
  static String presetName(Preset preset) => switch (preset) {
    Preset.tonight => 'Tonight',
    Preset.tomorrowMorning => 'Tomorrow morning',
    Preset.threeDaysLater => '3 days later',
    Preset.nextWeek => 'Next week',
  };
  static const customDateTime = 'Custom date and time…';
  static const remindMe = 'Remind me';
  static const remindMeHint = "Notify me when it's back";

  // Due dates on one-off items (E-019, M7 frames 19 to 22).
  static const dueDateNone = 'None. Optional, for a real deadline';
  static const addDueDate = 'Add';
  static const addDueDateLabel = 'Add a due date';
  static const clearDueDate = 'Clear due date';
  static String dueReminderName(DueReminder reminder) => switch (reminder) {
    DueReminder.onTheDay => 'On the day',
    DueReminder.dayBefore => '1 day before',
    DueReminder.threeDaysBefore => '3 days before',
    DueReminder.weekBefore => '1 week before',
    DueReminder.none => 'No reminder',
  };
  static String remindAt(String choice, String when) => '$choice · $when';
  static String dueTipEarly(String dueDay) =>
      "If it isn't done by then, Sahai reminds you again on $dueDay. "
      'Reminders get through even when this is set aside or waiting its '
      'turn.';
  static const dueTipOnTheDay =
      'Reminders get through even when this is set aside or waiting its '
      'turn.';
  static String dueOnDay(String day) => 'Due $day';
  static String remindSheetFooter(String time) =>
      'At $time, your Reminder time in Settings. An early reminder is '
      "followed by one on the day if it still isn't done. Choices already "
      'past are greyed.';
  static const remindOff = 'Remind me is off';
  static String setAsideUntil(String when) => 'Set aside until $when';
  static const todayWord = 'Today';
  static const tonightWord = 'Tonight';
  static String inMinutes(int n) => 'in $n min';
  static String inHours(int n) => 'in $n h';
  static String inDays(int n) => n == 1 ? 'in 1 day' : 'in $n days';

  // Due labels (M4 frame 1).
  static const dueToday = 'Due today';
  static String dueOn(String date) => 'Due $date';
  static String daysOverdue(int n) =>
      n == 1 ? '1 day overdue' : '$n days overdue';
  static const repeatsLabel = 'Repeats';

  // Repeat form (M4 frames 2 to 4).
  static const repeat = 'Repeat';
  static const repeatHint = 'For routines like bills and rent';
  static const every = 'Every';
  static const period = 'Period';
  static const onDay = 'On day';
  static const onWeekdays = 'On';
  static const inMonth = 'In month';
  static const lastDayHint =
      "Days 29 to 31 use the month's last day when needed.";
  static const nextDue = 'Next due';
  static const repeatFromLabel = 'Repeat from';
  static const dueDate = 'Due date';
  static const completionDate = 'Completion date';
  static const fromDueHint =
      'Paid late? The next date still follows the due date.';
  static const fromCompletionHint =
      'The next date counts from the day you finish it.';
  static const showBeforeDue = 'Show before due (days)';
  static const everyError = 'Enter 1 or more';
  static const leadError = 'Enter 0 or more';
  static const appearsToday = 'Appears today';
  static String appears(String date) => 'Appears $date';

  static String periodName(Frequency frequency, {required int interval}) {
    final name = switch (frequency) {
      Frequency.daily => 'Day',
      Frequency.weekly => 'Week',
      Frequency.monthly => 'Month',
      Frequency.yearly => 'Year',
    };
    return interval == 1 ? name : '${name}s';
  }

  static String frequencyName(Frequency frequency) => switch (frequency) {
    Frequency.daily => 'Daily',
    Frequency.weekly => 'Weekly',
    Frequency.monthly => 'Monthly',
    Frequency.yearly => 'Yearly',
  };

  /// "Every 2 months".
  static String everyN(int n, Frequency frequency) =>
      'Every $n ${periodName(frequency, interval: n).toLowerCase()}';

  /// Uses [DateTime.monday] to [DateTime.sunday].
  static String weekdayName(int weekday) => const [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ][weekday - 1];
  static String weekdayAbbreviation(int weekday) =>
      weekdayName(weekday).substring(0, 3);
  static String weekdayButton(int weekday) =>
      weekdayName(weekday).substring(0, 2);
  static String monthName(int month) => const [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ][month - 1];

  /// "the 1st", "the 22nd", "the 13th".
  static String theDay(int day) {
    final suffix = switch ((day % 100, day % 10)) {
      (11 || 12 || 13, _) => 'th',
      (_, 1) => 'st',
      (_, 2) => 'nd',
      (_, 3) => 'rd',
      _ => 'th',
    };
    return 'the $day$suffix';
  }

  /// "Repeats monthly on the 5th", with [every] already in lower case.
  static String repeats(
    String every, {
    String? on,
    required bool fromCompletion,
  }) => [
    'Repeats $every',
    if (on != null) 'on $on',
    if (fromCompletion) 'from completion',
  ].join(' ');

  // Recurring actions (M4 frames 5, 6, 9, 11).
  static const skipOccurrence = 'Skip this occurrence';
  static const stopRepeating = 'Stop repeating';
  static String nextDueOn(String date) => 'Next due $date';
  static String doneNextDue(String date) => 'Done. Next due $date';
  static String skippedNextDue(String date) => 'Skipped. Next due $date';
  static String noLongerRepeats(String title) => '$title no longer repeats';
  static String notOnSummary(String title, String date) =>
      "$title is set aside until $date, so this isn't on the Summary.";
  static const waitsForEarlier =
      "This waits for an earlier step, so it isn't on the Summary.";
  static const changeDueDate = 'Change due date';

  // Custom time (frame 6).
  static String enterTime(String date) => '$date · Enter time';
  static const hour = 'Hour';
  static const minute = 'Minute';
  static const am = 'AM';
  static const pm = 'PM';
  static const ok = 'OK';
  static const chooseOnClock = 'Choose on a clock';
  static const invalidTime = 'Enter a valid time';
  static String pickTimeAfter(String time) => 'Pick a time after $time';

  // Set-Aside page (frames 8–10).
  static const groupToday = 'Today';
  static const groupTomorrow = 'Tomorrow';
  static const groupLater = 'Later';
  static const wakeNow = 'Wake now';
  static String wakeNowTooltip(String title) => 'Wake $title now';
  static String hides(String counts) => 'Hides $counts';
  static const hiddenUntilThen = 'Hidden until then';
  static String backAt(String when) => 'back $when';
  static const nothingSetAside = 'Nothing set aside';
  static const nothingSetAsideBody =
      'Tap the clock on a Summary card to set something aside until later. '
      'It waits here until then.';

  // Explorer (frames 11, 12).
  static String back(String when) => 'Back $when';
  static String hiddenWhile(String title) => 'Hidden while $title is set aside';
  static const setAsideMenu = 'Set aside…';
  static const changeSetAsideTime = 'Change set-aside time';

  // Notifications (frame 13) and Settings (frame 14).
  static String isBack(String title) => '$title is back';
  static String itemsBack(int n) => '$n items are back';
  static String isDueOn(String title, String date) => '$title is due $date';
  static String isDueToday(String title) => '$title is due today';
  static String itemsDueToday(int n) => '$n items are due today';
  static String itemsDue(int n) => '$n items are due';

  /// One line of a grouped reminder whose items are due on different days.
  static String dueLine(String title, String due) => '$title$separator$due';
  static const remindersChannel = 'Reminders';
  static const remindersChannelDescription =
      'When something you set aside comes back, or a recurring item is due';
  static const remindersSection = 'Reminders';
  static const notifications = 'Notifications';
  static const notificationsHint =
      'Tell me when something I set aside comes back, or a recurring item is '
      'due';
  static const exactReminders = 'Exact reminders';
  // E-012: inexact reminders can be up to about an hour late.
  static const exactRemindersHint =
      'Reminders can arrive late, usually within an hour. Turn on to ask '
      'Android for exact alarms.';

  // Context groups on the Summary (M5 frames 1 to 6).
  static const noGroup = 'No group';
  static const emptyGroup = 'empty';
  static String movedTo(String group) => 'Moved to $group';
  static String groupHeader(String group, int n) =>
      n == 1 ? '$group, 1 card' : '$group, $n cards';
  static String dropInGroup(String group) => 'Drop here to move to $group';
  static const contextGroup = 'Context group';
  static String setHere(String group) => '$group${separator}set here';
  static String groupFrom(String group, String source) =>
      '$group${separator}from $source';
  static String positionIn(int place, int of, String group) =>
      'Position $place of $of in $group';
  static String positionOnSummary(int place, int of) =>
      'Position $place of $of on the Summary';
  static String moveCardUp(String title) => 'Move $title up on the Summary';
  static String moveCardDown(String title) => 'Move $title down on the Summary';

  // Group picker and forms (frames 7 and 8).
  static String sameAs(String title) => 'Same as $title';
  static String keepOutOf(String group) => 'Keep this item out of $group';
  static const newGroup = 'New group';
  static String cardsAppearHere(String group) =>
      '$group${separator}its cards appear here';

  // Settings and the groups list (frames 11 to 14).
  static const summarySection = 'Summary';
  static const contextGroups = 'Context groups';
  static String groupCount(int n) => switch (n) {
    0 => 'No groups yet',
    1 => '1 group',
    _ => '$n groups',
  };
  static const groupsHint =
      'Shown on the Summary in this order. No group comes last.';
  static const noGroupsYet =
      'Groups sort your Summary by where you are or what you need, such as '
      'At laptop or Errands.';
  static String setOnItems(int n) => switch (n) {
    0 => 'Not set on anything yet',
    1 => 'Set on 1 item',
    _ => 'Set on $n items',
  };
  static const editGroup = 'Edit group';
  static const nameLabel = 'Name';
  static const iconLabel = 'Icon (optional)';
  static const noIcon = 'None';
  static const deleteGroup = 'Delete group';
  static String deleteGroupHint(int n) => switch (n) {
    0 => "It isn't set on anything.",
    1 => 'Its 1 item follows the group above it, or goes to No group.',
    _ => 'Its $n items follow the group above them, or go to No group.',
  };
  static String moveGroupUp(String group) => 'Move $group up';
  static String moveGroupDown(String group) => 'Move $group down';
  static String iconName(String name) => switch (name) {
    'laptop' => 'Laptop',
    'bag' => 'Shopping bag',
    'home' => 'Home',
    'phone' => 'Phone',
    'car' => 'Car',
    'work' => 'Briefcase',
    'person' => 'Person',
    'document' => 'Document',
    'place' => 'Place',
    _ => name,
  };

  // Capture (M6 frames 1 to 12).
  static const captureHint = 'Capture a thought…';
  static const nothingCaptured = 'Nothing captured yet';
  static const nothingCapturedBody =
      'Type a thought above, tap the home-screen widget, or share text from '
      'another app. It can be one line or a whole list. It waits here until '
      'you make items from it.';
  static String itemsMade(int n) => '$n item${n == 1 ? '' : 's'} made';
  static const create = 'Create';
  static const createFromThis = 'Create an item from this capture';
  static const captureActions = 'Actions for this capture';
  static const createAnItem = 'Create an item';
  static const createAnItemHint = 'Project, task, subtask or stream item';
  static String capturedOn(String when) => 'Captured $when';
  static const captureDeleted = 'Capture deleted';
  static const editCapture = 'Edit capture';
  static String editKeepsTime(String when) =>
      'Captured $when. Editing keeps this time.';
  static const createItem = 'Create item';
  static const fromYourCapture = 'From your capture';
  static const whatToMake = 'What to make';
  static const goesIn = 'Goes in';
  static const chooseTypeFirst = 'Choose what to make first';
  static String pickA(NodeType type) => 'Pick a ${_typeNoun(type)}';
  static String searchPlaces(NodeType type) => 'Search ${_plural(type)}';
  static String goesInHint(NodeType type, NodeType parentType) =>
      'A ${_typeNoun(type)} goes in a ${_typeNoun(parentType)}.';
  static String noPlaces(NodeType type) =>
      'No ${_plural(type)} yet. Add one in the Explorer first.';
  static const noMatches = 'Nothing matches.';
  static const removeCaptureTitle = 'Remove this capture?';
  static String removeCaptureBody(String title, String place) =>
      '$title is now in $place. Keep the capture if you want to make more '
      'items from it.';
  static const keep = 'Keep';
  static const remove = 'Remove';
  static String createdItem(String title) => 'Created $title';
  static String createdAndRemoved(String title) =>
      'Created $title${separator}capture removed';

  // The capture dialog outside the app (M6 frames 14, 16 and 17).
  static const savedToCapture = 'Saved to Sahai Capture';
  static const captureSaveFailed =
      "Couldn't save. Your text is still here, so try again.";

  // Smart capture: suggestion cards (M9, decision record 0011).
  static const sahaiSuggests = 'Sahai suggests';
  static const acceptAll = 'Accept all';
  static const accept = 'Accept';
  static const dismiss = 'Dismiss';
  static const rename = 'Rename';
  static const renameItem = 'Change the title';
  static const itemTitle = 'Title';
  static const newBadge = 'New';
  static const selected = 'Selected';
  static const domainLevel = 'Domain';
  static const parentLevel = 'Parent task';
  static const noParent = 'None';
  static String levelChip(String level, String title, {required bool isNew}) =>
      '$level: $title${isNew ? ', new' : ''}. Change $level';
  static String chooseLevel(String level) =>
      'Choose the ${level.toLowerCase()}';
  static String newLevel(NodeType type) => 'New ${_typeNoun(type)}…';
  static String nameNew(NodeType type) => 'Name the new ${_typeNoun(type)}';
  static const add = 'Add';
  static const noParentHint = 'Goes straight in the project';
  static const newHint = 'Sahai will make this when you accept';
  static String similarTo(String title) => 'Looks like $title, already there';
  static const skipDuplicate = 'Skip it';
  static String filedIn(String place) => 'Filed in $place';
  static String filedCount(int n) => 'Filed $n items';
  static const suggestionDismissed = 'Suggestion dismissed';
  static const skippedDuplicate = 'Skipped, already there';
  static String acceptLabel(String title) => 'Accept $title';
  static String dismissLabel(String title) => 'Dismiss $title';

  // Smart capture: What Sahai has learned (M9).
  static const smartCaptureSection = 'Smart capture';
  static const learnedTitle = 'What Sahai has learned';
  static const learnedHint =
      'Filing on its own, people, rules, splitting and speech fixes';
  static const autoFile = 'File on its own when sure';
  static const autoFileHint =
      'Only in a domain where at least 9 of its last 10 or more suggestions '
      'were right as they were, and only into places that exist. You can '
      'always undo.';
  static const howSureSection = 'How sure Sahai is';
  static const noDomainsYet =
      'Nothing filed yet. Accept or fix a suggestion in Capture to start.';
  static String trustLine(int unchanged, int count, {required bool trusted}) =>
      count == 0
      ? 'Nothing filed here yet'
      : '$unchanged of the last $count right as suggested'
            '${trusted ? '$separator files on its own' : '$separator asks first'}';
  static const rulesSection = 'Rules';
  static const noRules =
      'None yet. When you move a suggestion somewhere else, Sahai notes a '
      'word from it here.';
  static String keywordRule(String word, String place) =>
      'Text with "$word" goes to $place';
  static String aliasRule(String name, String place) => '"$name" means $place';
  static const learnedRule = 'Learned from your changes';
  static const manualRule = 'Added by you';
  static String deleteRule(String rule) => 'Delete the rule: $rule';
  static const ruleDeleted = 'Rule deleted';
  static const addRule = 'Add a rule';
  static const ruleWord = 'When the text has';
  static const ruleWordHint = 'A word or name, such as Aslam';
  static const rulePlace = 'Send it to';
  // M10: Join and Split on cards (E-028).
  static const moreForCard = 'More';
  static String moreFor(String title) => 'More for $title';
  static const joinAbove = 'Join with the one above';
  static const splitHere = 'Split into two…';
  static const splitTitle = 'Where does the second item start?';
  static const splitHint = 'Tap the word the new item starts with.';
  static const split = 'Split';
  static const joined = 'Joined into one item';
  static const splitDone = 'Split into two items';
  static const splitSection = 'How captures are split';
  static const noSplitRules =
      'None yet. Join two suggestions, or split one, and Sahai notes it here.';
  static String joinRule(String first, String second) =>
      'Keep "$first …" and "$second …" together';
  static String splitWordRule(String word) => 'Start a new item at "$word"';
  static String exactSplitRule(String before, String after) =>
      'Split "$before | $after"';
  static const editSplitRule = 'Change the rule';
  static const joinFirst = 'First item starts with';
  static const joinSecond = 'Second item starts with';
  static const splitWord = 'New item starts at';
  static String useThis(String rule) => 'Use: $rule';
  static const off = 'Off';

  // M10: People and connections (E-024).
  static const connectionsSection = 'People and connections';
  static const noConnections =
      'None yet. When you file an item that names someone, Sahai notes them '
      'and where it went.';
  static const addConnection = 'Add a person';
  static const connectionName = 'Name';
  static const connectionNameHint = 'Such as Sameer';
  static const connectionRelation = 'What they are to you';
  static const connectionRelationHint = 'Such as father or investor';
  static const otherNames = 'Other names';
  static const otherNamesHint = 'Separate with commas, such as Dad, Abba';
  static const connectionPlaces = 'Their places';
  static const noConnectionPlaces =
      'No places yet. Text that names them gives no hint until you add one.';
  static const addPlace = 'Add a place';
  static String removePlace(String place) => 'Remove $place';
  static const placeRemoved = 'Place removed';
  static const useConnection = 'Use this connection';
  static const useConnectionHint =
      'When text names them, their places get more likely';
  static const editConnection = 'Change name and details';
  static const deleteConnection = 'Delete this connection';
  static const connectionDeleted = 'Connection deleted';
  static String connectionTitle(String name, String? relation) =>
      relation == null ? name : '$name$separator$relation';
  static String connectionPlacesLine(List<String> places) =>
      places.isEmpty ? 'No places' : places.join(', ');
  static String becauseOf(List<String> names) =>
      'Because of ${names.join(' and ')}';
  static const choosePlace = 'Choose a place';

  // M10: Speaking a capture (E-026).
  static const speak = 'Speak a capture';
  static const stopListening = 'Stop listening';
  static const listening = 'Listening…';
  static const micRefused =
      'Sahai needs the microphone to listen. You can allow it in Android '
      'settings, under Apps › Sahai › Permissions.';
  static const noSpeechHeard = "Didn't catch that. Try again.";
  static const speechLanguageMissing =
      "This phone's speech recogniser doesn't have your language yet. "
      'Android can download it in its speech settings.';
  static const speechStopped = 'Listening stopped. Try again.';
  static String fixPair(String from, String to) => '"$from" → $to';
  static String speechFixed(List<String> pairs) => 'Fixed ${pairs.join(', ')}';
  static String speechLearned(List<String> pairs) =>
      'Sahai learned ${pairs.join(', ')}';

  // M10: Speech fixes (E-025).
  static const speechFixesSection = 'Speech fixes';
  static const noSpeechFixes =
      'None yet. When you correct what the microphone heard, Sahai notes the '
      'fix here.';
  static const addSpeechFix = 'Add a speech fix';
  static const heardLabel = 'When it hears';
  static const heardHint = 'Such as S I O';
  static const meantLabel = 'Write';
  static const meantHint = 'Such as SEO';
  static String speechFixText(String heard, String meant) =>
      '"$heard" becomes $meant';
  static String deleteSpeechFix(String fix) => 'Delete the fix: $fix';
  static const speechFixDeleted = 'Speech fix deleted';
  static const editSpeechFix = 'Change the fix';

  static const forgetLearning = 'Forget what Sahai learned';
  static const forgetLearningHint =
      'Clears its notes and the rules it learned. Rules you added stay.';
  static const forgetTitle = 'Forget what Sahai learned?';
  static const forgetBody =
      'Sahai goes back to guessing from your tree alone and asks before '
      'filing anything. Your items, captures and the rules you added stay.';
  static const forget = 'Forget';
  static const forgotten = 'Sahai has forgotten what it learned';

  // The full Settings screen (M7 frames 10 to 13).
  static const setAsideSection = 'Set aside';
  static const setAsidePresets = 'Set-aside presets';
  static const dayStartsAt = 'Day starts at';
  static const dayStartsAtHint =
      'Until then, it still counts as the night '
      'before';
  static const dayStartsAtBody =
      'Before this hour, Sahai still counts it as the night before. At '
      '1:30 AM, Tomorrow morning means later this morning, and Due today '
      "still means yesterday's date.";
  static String dayStartChoice(String time, int minutes) => switch (minutes) {
    0 => '$time (midnight)',
    240 => '$time (default)',
    _ => time,
  };
  static const recurringSection = 'Recurring items';
  static const showBeforeDueSetting = 'Show before due';
  static const showBeforeDueSettingHint =
      'For new recurring items. Each item can change its own.';
  static String daysCount(int n) => n == 1 ? '1 day' : '$n days';
  static const daysLabel = 'Days';
  static const reminderTime = 'Reminder time';
  static const reminderTimeHint =
      'When recurring items remind you on the day they show';
  static const helpSection = 'Help';

  // Backup (PRD 3, 8.6, M7 frames 10 and 14).
  static const backupSection = 'Backup';
  static const dataOnPhone = 'Data on this phone';
  static String megabytes(String amount) => '$amount MB';
  static const backupExplained =
      'Android copies it to your Google account when the phone is idle, '
      'charging and on Wi-Fi, and brings it back when you reinstall Sahai or '
      'set up a new phone. Only you can reach that copy.';
  static const backupWarningTitle = 'Backup may stop soon.';
  static const backupWarningBody =
      ' Android backs up at most 25 MB for each app, and stops without '
      'telling you when an app goes over. Sahai keeps working, but a new '
      'phone might not get your data back. Old activity is already shrunk '
      'to daily totals to save space.';
  static const replayOnboarding = 'Replay onboarding';
  static const replayOnboardingHint = 'Walk through the first steps again';
  static const aboutSahai = 'About Sahai';
  static String aboutHint(String? version) => version == null
      ? "Privacy, and what's coming"
      : "Version $version, privacy, and what's coming";
  static const sendFeedback = 'Send feedback';
  static const sendFeedbackHint =
      'Opens your email app. Sahai sends nothing itself.';
  static String feedbackSubject(String? version) =>
      version == null ? 'Sahai feedback' : 'Sahai feedback ($version)';
  static const noEmailApp =
      'No email app found. Install or set up one to send feedback.';

  // About (M7 frame 15).
  static String versionLine(String version) => 'Version $version';
  static const yourData = 'Your data';
  static const yourDataBody =
      'Everything stays on this phone. Sahai has no internet access, no '
      'account, no ads and no tracking. The only copy that leaves the phone '
      "is Android's own backup to your Google account.";
  static const whatsComing = "What's coming";
  static const nextHeading = 'Next';
  static const comingNext = [
    'AI that suggests and never decides: turn a brain dump into tasks, and '
        'get a suggested order for your day. You bring your own AI key, and '
        'see what would be sent before anything is.',
    'Voice capture from the widget',
    'Export and import your data',
    'An iPhone app',
  ];
  static const laterHeading = 'Later';
  static const comingLater = [
    'Sync between your own devices, encrypted, through your Google Drive',
  ];
  static const moreHeading = 'More';
  static const licences = 'Open-source licences';

  // Privacy policy (M8 frames 6 and 7, AT-122). The hosted copy on GitHub
  // Pages carries the same text, so change both together.
  static const privacyPolicy = 'Privacy policy';
  static const privacyPolicyHint = 'What Sahai keeps, and where';
  static const privacyWebAddress = 'finusam.github.io/SAHAI/privacy';
  static const privacyUpdated =
      'Version 0.9.0, December 2026. Also at $privacyWebAddress';
  static const privacySummary =
      'Sahai keeps what you write on your phone, and sends nothing anywhere.';

  /// Each section's heading and lines. A section with more than one line
  /// is shown as a list.
  static const privacySections = <(String, List<String>)>[
    (
      'What Sahai stores',
      [
        'Your areas, projects, tasks, streams, captures and settings, and a '
            'log of what you did with them (such as done, set aside or '
            "skipped), used for the app's own features. All of it is in one "
            'database on this phone.',
      ],
    ),
    (
      'Smart capture',
      [
        'Sahai suggests where each captured thought goes with a model that '
            'runs on this phone, not on a server.',
        'It learns from what you accept, change or dismiss. It keeps the text '
            'of each piece with where it went, and the rules it learned, in '
            'the same database as everything else.',
        'It also notes the names of people in what you file, and where those '
            'items went, so that naming them later points to the right place. '
            "Names stay in the database on this phone and aren't written to "
            'the activity log.',
        'Settings › What Sahai has learned shows those rules and people, lets '
            'you change or delete any of them, and can make Sahai forget all '
            'it learned.',
      ],
    ),
    (
      'Speaking a capture',
      [
        "The microphone uses your phone's own on-device speech recogniser. "
            'Sahai never uses a recogniser that sends audio to a server, and '
            "doesn't offer the microphone on phones without an on-device one.",
        'Sahai asks for the microphone permission the first time you tap it. '
            'It listens only while the microphone shows it is on, and never '
            'records or keeps the audio.',
        'When you correct what it heard, Sahai keeps the fix (such as "S I O" '
            'becomes SEO) on this phone, and you can change or delete it.',
      ],
    ),
    (
      'What leaves your phone',
      [
        "Nothing is sent by Sahai. It has no internet permission, so it can't.",
        'No account, no analytics, no ads, no crash reports, no tracking.',
      ],
    ),
    (
      'Android backup',
      [
        "If backup is on in your phone's settings, Android copies Sahai's "
            'data to your own Google account and brings it back on a '
            'reinstall or a new phone. Google handles that copy under its own '
            "privacy policy. The developer can't see it.",
      ],
    ),
    (
      'Send feedback',
      [
        'Opens your email app with an empty message. Only what you choose to '
            'write and send reaches the developer, by email.',
      ],
    ),
    (
      'Reminders',
      [
        'Reminders are scheduled on the phone by Android. Nothing about them '
            'leaves the phone.',
      ],
    ),
    (
      'Removing your data',
      [
        'Uninstalling Sahai, or clearing its storage, deletes everything on '
            "the phone. The backup copy can be deleted in your Google account's "
            'backup settings.',
      ],
    ),
  ];
  static const privacyContactHeading = 'Changes and contact';
  static String privacyContact(String address) =>
      'Any change is posted at the address above with its date. '
      'Questions: $address';

  // Set-aside presets (M7 frames 11 and 12).
  static const presetsIntro =
      'The times offered in Set aside. Tap one to change it.';
  static String presetHint(Preset preset) => switch (preset) {
    Preset.tonight => 'Hidden once this time has passed',
    Preset.tomorrowMorning => 'The next day, counted from Day starts at',
    Preset.threeDaysLater => 'Three days from today',
    Preset.nextWeek => 'Next Monday',
  };
  static String presetSummary(Preset preset, String time) =>
      preset == Preset.nextWeek
      ? '${presetName(preset)} Mon $time'
      : '${presetName(preset)} $time';
  static const presetsNote =
      'A new time applies the next time you set something aside. Items '
      'already set aside keep their time.';
  static const resetToDefaults = 'Reset to defaults';
  static String changePresetTime(String preset) => 'Time for $preset';

  static const notInPractice = 'Explorer opens after the practice.';

  // Onboarding (PRD 8.1, M7 frames 1 to 9 and 16).
  static const skip = 'Skip';
  static const next = 'Next';
  static const backButton = 'Back';
  static const startWithMind = "Tell Sahai what's on your mind";
  static const stepByStep = 'Set it up step by step';
  static const welcomeTitle = 'Welcome to Sahai';
  static const welcomeBody1 =
      'Sahai shows you one next step at a time, so a long list never buries '
      'what to do now.';
  static const welcomeBody2 =
      "Start with what's on your mind and Sahai suggests where each thing "
      'goes, or set up your first project step by step. Either way it is your '
      "real work, with no sample data to clear away afterwards.";
  static const mindTitle = "What's on your mind?";
  static const mindBody =
      'Type everything you need to do, as it comes: one per line, or in '
      'sentences. Sahai suggests a place for each, and learns from what you '
      'change.';
  static const mindHint =
      'Email Aslam about the quote, book the dentist, renew the car '
      'insurance…';
  static const mindNote =
      'Sahai works it out on this phone. Nothing you type is sent anywhere.';
  static const sortItOut = 'Sort it out';
  static const mindSaved =
      'Accept or change each suggestion. Each change teaches Sahai.';
  static const welcomeNote =
      "Skip any step. Anything you've added by then is kept. You can replay "
      'this from Settings.';
  static String stepOf(int step) => 'Step $step of 4';
  static const areasTitle = 'Name your areas';
  static const areasBody =
      'Areas are the big parts of your life or work. Everything you add lives '
      'in one. Start with one or two.';
  static const firstArea = 'First area';
  static const firstAreaHint = 'For example your company, your job, or Studies';
  static const secondArea = 'Second area (optional)';
  static const secondAreaHint = 'For example Personal, Home, or Family';
  static const areasNote =
      'You can add more areas, rename them or delete them later in Explorer.';
  static const projectTitle = 'Add something real';
  static const projectBody =
      "Pick one project you're working on now, and the first task it needs.";
  static const whichArea = 'In which area?';
  static const projectLabel = 'Project';
  static const projectHint =
      'Something with an end, like Website relaunch or Move house';
  static const firstTaskLabel = 'Its first task';
  static const firstTaskHint = 'The first thing the project needs done';
  static const subtasksTitle = 'Break it into two steps';
  static String subtasksBody(String task) =>
      'What are the first two things to do for $task?';
  static String subtaskLabel(int n) => 'Subtask $n';
  static const subtaskHint = 'Small enough to finish in one sitting';
  static const subtasksNote =
      "Order matters. Sahai shows subtask 1 first, and subtask 2 only when "
      "it's done. You can add more steps later.";
  static const whatYoureMaking = "What you're making";
  static const revealTitle = 'This is your Summary';
  static const revealBody = 'It shows only what you can do next.';
  static const whyOnlyOne = 'Why only one?';
  static String whyOnlyOneBody(String first, String second) =>
      ' $second waits its turn, because you said it comes second. When '
      '$first is done, it takes its place. So the Summary never turns into a '
      'long list.';
  static const tryIt = 'Try it';
  static const practiceBanner = 'Step 4 of 4 · Practice: nothing here is saved';
  static String practiceTick(String first) =>
      'Tick off $first: tap its circle, as if it were done.';
  static String practiceUndo(String first, String second) =>
      'You ticked off $first, and $second took its place. Now tap Undo to '
      'bring it back.';
  static const bringItBack = 'Bring it back';
  static String practiceSetAside(String first) =>
      'Now set $first aside: tap its clock and pick a time.';
  static String practiceOpenSetAside(String first, String second) =>
      'You set $first aside, and $second took its place. Now open Set-Aside.';
  static String practiceWake(String first) =>
      'Everything set aside waits here until its time. Tap Wake now, and '
      '$first goes straight back to the Summary.';
  static String coachStep(int n) => '$n of 3.';
  static const finishTitle = "That's the whole idea";
  static const finishBody =
      "Do what the Summary shows. Set aside what can't happen yet. The next "
      'step appears on its own.';
  static const oneMoreThing = 'One more thing.';
  static String signOffNote(String task) =>
      ' When both subtasks are done, $task comes back once more for you to '
      'sign off. Nothing is marked finished until you say so.';
  static String practiceUndone(String first) =>
      'The practice was undone. Your project is exactly as you made it, with '
      '$first on the Summary.';
  static const addTheRest =
      'Add the rest of your work in Explorer, or jot things down in Capture '
      'and sort them later.';
  static const goToSummary = 'Go to my Summary';
  static const replayTitle = 'Replay onboarding?';
  static const replayBody =
      "You'll go through the first steps again. Anything you add there is "
      'saved as new, next to what you already have, and the practice step '
      'changes nothing. Skip at any step to come back.';
  static const replay = 'Replay';

  // Refusals (ActionRejected reasons).
  static const notFound = 'That item no longer exists.';
  static const emptyTitleError = 'Give it a title.';
  static const emptyCaptureError = 'Type something to capture.';
  static const invalidParent = "That item can't go there.";
  static const noStatus = "Domains and streams can't be marked done.";
  static const lockedTask = 'Finish the task before it first.';
  static const hasTodoChildren = 'Finish or delete what is inside it first.';
  static const alreadyDone = 'That item is already done.';
  static const notDone = 'That item is not done.';
  static const pastWakeTime = 'Pick a time in the future.';
  static const notSetAside = 'That item is not set aside.';
  static const cantRepeat = 'Only stream items that are not done can repeat.';
  static const notRecurring = 'That item does not repeat.';
  static const staleUndo = 'That item has already moved on.';
  static const nothingToReopen = 'There is nothing to reopen.';
  static const cantHaveDueDate =
      'Only items you can tick off can have a due date.';
  static const pastDueDate = 'Pick today or a later day.';
  static const noSuchGroup = 'That group no longer exists.';
  static const cardNotShowing = 'That item is not on the Summary right now.';
}
