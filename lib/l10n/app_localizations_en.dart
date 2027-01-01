// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appName => 'MNSCloud Atendimento';

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'System language';

  @override
  String get languagePt => 'Português';

  @override
  String get languageEn => 'English';

  @override
  String get languageEs => 'Español';

  @override
  String get signOut => 'Sign out';

  @override
  String signedInAs(String name) {
    return 'Signed in as $name';
  }

  @override
  String get checkingSession => 'Checking your session…';

  @override
  String get redirectingToSignIn => 'Taking you to sign in…';

  @override
  String get sessionError =>
      'Could not load your session. Check your connection and try again.';

  @override
  String get noEnvironment =>
      'Your user has no environment with access to Conversations.';

  @override
  String get retry => 'Try again';

  @override
  String get close => 'Close';

  @override
  String get cancel => 'Cancel';

  @override
  String get environment => 'Environment';

  @override
  String get tabMine => 'Mine';

  @override
  String get tabQueue => 'Queue';

  @override
  String get tabAll => 'All';

  @override
  String get searchHint => 'Search name, phone, e-mail or subject';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get account => 'Account';

  @override
  String get allAccounts => 'All accounts';

  @override
  String get emptyList => 'No conversations here.';

  @override
  String get selectConversation => 'Select a conversation to start.';

  @override
  String get loadListFailed => 'Could not load the conversations.';

  @override
  String get loadThreadFailed => 'Could not load the messages.';

  @override
  String get loadOlder => 'Load older messages';

  @override
  String get noMessages => 'No messages yet.';

  @override
  String get visitor => 'Visitor';

  @override
  String get backToList => 'Back to the list';

  @override
  String get channelWhatsapp => 'WhatsApp';

  @override
  String get channelWebchat => 'Web chat';

  @override
  String get channelInstagram => 'Instagram';

  @override
  String get channelMessenger => 'Messenger';

  @override
  String get channelTelegram => 'Telegram';

  @override
  String get channelEmail => 'E-mail';

  @override
  String get channelInternal => 'Internal';

  @override
  String get channelOther => 'Channel';

  @override
  String get stateOpen => 'Open';

  @override
  String get statePending => 'Waiting for the contact';

  @override
  String get stateSnoozed => 'Snoozed';

  @override
  String get stateResolved => 'Resolved';

  @override
  String get ticketStatusOpen => 'Open';

  @override
  String get ticketStatusInProgress => 'In progress';

  @override
  String get ticketStatusPending => 'Pending';

  @override
  String get ticketStatusResolved => 'Resolved';

  @override
  String get ticketStatusClosed => 'Closed';

  @override
  String get ticketStatusCanceled => 'Canceled';

  @override
  String get ticketLabel => 'Ticket';

  @override
  String get ticketTransferTitle => 'Transfer ticket';

  @override
  String get transferTicket => 'Transfer ticket';

  @override
  String get destinationTeam => 'Destination team';

  @override
  String get optionalAttendant => 'Attendant (optional)';

  @override
  String get requiredNote => 'Required note';

  @override
  String get requiredNoteError => 'The note is required';

  @override
  String get conversationClosed => 'Conversation closed';

  @override
  String get ticketResolved => 'Ticket resolved';

  @override
  String get resolveTicketAction => 'Resolve ticket';

  @override
  String get snapshotSaved => 'Conversation snapshot saved';

  @override
  String get snapshotAvailable => 'Immutable snapshot available';

  @override
  String ticketForwarded(String sector) {
    return 'Your ticket was forwarded to the $sector department.';
  }

  @override
  String get versionConflict => 'Version conflict';

  @override
  String get ticketNotFound => 'Ticket not found';

  @override
  String get ticketProtocolCopied => 'Protocol copied.';

  @override
  String get priorityLabel => 'Priority';

  @override
  String get priorityLow => 'Low';

  @override
  String get priorityNormal => 'Normal';

  @override
  String get priorityHigh => 'High';

  @override
  String get priorityUrgent => 'Urgent';

  @override
  String get deliveryReceived => 'Received';

  @override
  String get deliveryQueued => 'Waiting to send';

  @override
  String get deliverySent => 'Sent';

  @override
  String get deliveryDelivered => 'Delivered';

  @override
  String get deliveryRead => 'Read';

  @override
  String get deliveryFailed => 'Failed';

  @override
  String get internalNote => 'Internal note';

  @override
  String get modeReply => 'Reply';

  @override
  String get modeNote => 'Note';

  @override
  String get composerHintReply => 'Write a reply (type / for quick replies)';

  @override
  String get composerHintNote =>
      'Write an internal note, only the team sees it';

  @override
  String get send => 'Send';

  @override
  String get quickReplies => 'Quick replies';

  @override
  String get noQuickReplies => 'No quick replies available.';

  @override
  String get windowClosed =>
      'The reply window of this channel is closed. Only internal notes are possible.';

  @override
  String windowClosesAt(String time) {
    return 'Reply window closes at $time';
  }

  @override
  String get windowWarning => 'Reply window closing soon';

  @override
  String get windowClosedBadge => 'Reply window closed';

  @override
  String get sendFailed => 'Could not send the message. Tap send to try again.';

  @override
  String get windowClosedError =>
      'The reply window is closed. Add an internal note instead.';

  @override
  String get actionTake => 'Take';

  @override
  String get actionTransfer => 'Transfer';

  @override
  String get actionClose => 'Resolve';

  @override
  String get closeReasonLabel => 'Reason';

  @override
  String get closeNoteLabel => 'Note (optional)';

  @override
  String get resolveTicketLabel => 'Also resolve the ticket';

  @override
  String get closedByAgent => 'Agent';

  @override
  String get closedByCustomer => 'Customer';

  @override
  String get closedByInactivity => 'Inactivity';

  @override
  String get closedBySystem => 'System';

  @override
  String reopenCount(int count) {
    return 'Reopened $count times';
  }

  @override
  String get actionReopen => 'Reopen';

  @override
  String get actionSnooze => 'Snooze';

  @override
  String get actionContact => 'Contact details';

  @override
  String get actionMore => 'More actions';

  @override
  String get toastTaken => 'Conversation is now yours.';

  @override
  String get toastClosed => 'Conversation resolved.';

  @override
  String get toastReopened => 'Conversation reopened.';

  @override
  String get toastSnoozed => 'Conversation snoozed.';

  @override
  String get toastPriority => 'Priority changed.';

  @override
  String toastTransferred(String name) {
    return 'Conversation transferred to $name.';
  }

  @override
  String get actionFailed => 'Could not complete the action. Try again.';

  @override
  String get conflictReloaded =>
      'Someone else changed this conversation. It was reloaded: check it and try again.';

  @override
  String get transferTitle => 'Transfer conversation';

  @override
  String get transferSearch => 'Search a person or team';

  @override
  String get transferMembers => 'People';

  @override
  String get transferTeams => 'Teams';

  @override
  String get noResults => 'Nothing found.';

  @override
  String get snoozeTitle => 'Snooze until';

  @override
  String get snooze1h => 'In 1 hour';

  @override
  String get snooze3h => 'In 3 hours';

  @override
  String get snoozeTomorrow => 'Tomorrow at 08:00';

  @override
  String get snoozeNextWeek => 'Next Monday at 08:00';

  @override
  String get snoozePick => 'Pick date and time';

  @override
  String snoozedUntil(String time) {
    return 'Snoozed until $time';
  }

  @override
  String get contactPanel => 'Contact';

  @override
  String get contactName => 'Name';

  @override
  String get contactPhone => 'Phone';

  @override
  String get contactEmail => 'E-mail';

  @override
  String get contactChannel => 'Channel';

  @override
  String get contactAccount => 'Account';

  @override
  String get contactAssignee => 'Assigned to';

  @override
  String get contactUnassigned => 'Unassigned';

  @override
  String get contactCustomer => 'Customer';

  @override
  String get contactCrmContact => 'CRM contact';

  @override
  String get contactCrmLead => 'CRM lead';

  @override
  String get contactNoLinks => 'Not linked to a customer or CRM record.';

  @override
  String get callContact => 'Call contact';

  @override
  String get minimizePanel => 'Minimize';

  @override
  String get openInApp => 'Open in App';

  @override
  String unreadSummaryTooltip(int mine, int queue) {
    return 'Unread mine: $mine · Waiting in queue: $queue';
  }

  @override
  String get importantUpdate => 'Important update';

  @override
  String get newVersion => 'New version available';

  @override
  String get updateNow => 'Update now';

  @override
  String get updateAfterSending => 'Update after sending';

  @override
  String get later => 'Later';

  @override
  String get updateHelp =>
      'A new version is ready. Update when you are not writing a message.';

  @override
  String get versionUnsupported =>
      'This app version is no longer supported. Update the app from the store or with your administrator to continue.';

  @override
  String get installApp => 'Install app';

  @override
  String get installIosSteps =>
      'In Safari, tap Share and then \"Add to Home Screen\".';

  @override
  String get alertsMenu => 'Alerts and notifications';

  @override
  String get alertsTitle => 'Alerts';

  @override
  String get notifStatusUnsupported =>
      'This browser does not support push notifications.';

  @override
  String get notifStatusNeedsInstall =>
      'On iPhone and iPad, notifications only work with the app installed on the Home Screen. Tap Share and “Add to Home Screen”, open the app from there and come back to this screen.';

  @override
  String get notifStatusDenied =>
      'Notifications are blocked in this browser. To turn them on, open the site settings (padlock next to the address), allow Notifications and reload the page.';

  @override
  String get notifStatusOff => 'Notifications are off on this device.';

  @override
  String get notifStatusEnabling => 'Turning on…';

  @override
  String get notifStatusActive => 'Notifications are on for this device.';

  @override
  String get notifEnable => 'Turn on notifications';

  @override
  String get notifDisable => 'Turn off on this device';

  @override
  String get notifRecheck => 'Check again';

  @override
  String get notifDevices => 'My devices';

  @override
  String get notifNoDevices => 'No registered devices.';

  @override
  String get notifThisDevice => 'This device';

  @override
  String get notifRevoke => 'Remove device';

  @override
  String notifLastSeen(String date) {
    return 'Last seen $date';
  }

  @override
  String get notifPreferences => 'What to notify';

  @override
  String get notifPrefAssigned => 'Conversations assigned to me';

  @override
  String get notifPrefMentions => 'Mentions';

  @override
  String get notifSoon => 'Coming soon';

  @override
  String get notifPrefTransfers => 'Transfers to me';

  @override
  String get notifPrefTeamQueue => 'Team queue (new unassigned conversations)';

  @override
  String get notifQuietHours => 'Quiet hours';

  @override
  String get notifQuietStart => 'Start';

  @override
  String get notifQuietEnd => 'End';

  @override
  String get notifProblemLoad => 'Could not load notifications.';

  @override
  String get notifProblemEnable =>
      'Could not turn on notifications. Try again.';

  @override
  String get notifProblemDisable => 'Could not turn off notifications.';

  @override
  String get notifProblemRevoke => 'Could not remove the device.';

  @override
  String get notifProblemPreferences => 'Could not save the preferences.';

  @override
  String get notifTimeZone => 'Time zone';

  @override
  String get notifProblemRevokedByAdmin =>
      'This device was disconnected by the administrator.';

  @override
  String get notifProblemDeviceLimit =>
      'Device limit reached. Remove a device from the list and try again.';

  @override
  String get presenceTitle => 'Status and preferences';

  @override
  String get presenceStatusSection => 'Your status';

  @override
  String get presenceAvailable => 'Available';

  @override
  String get presenceBusy => 'Busy';

  @override
  String get presenceAway => 'Away';

  @override
  String get presenceOffline => 'Offline';

  @override
  String presenceStatusChip(String status) {
    return 'Status: $status';
  }

  @override
  String get mobileDuty => 'Mobile duty';

  @override
  String get mobileDutyHelp =>
      'Keep receiving new conversations while the app is closed. Without it you only receive them while this screen is open.';

  @override
  String get capacityLabel => 'Capacity';

  @override
  String capacityHelp(int open) {
    return 'Most open conversations you take at once ($open open now).';
  }

  @override
  String get capacityDecrease => 'Decrease capacity';

  @override
  String get capacityIncrease => 'Increase capacity';

  @override
  String get shiftEnds => 'Shift ends at';

  @override
  String get shiftEndsHelp => 'After this time your status becomes Away.';

  @override
  String get shiftNone => 'No end time';

  @override
  String get shiftPick => 'Set time';

  @override
  String get shiftClear => 'Clear';

  @override
  String get presenceLoadFailed => 'Could not load your status.';

  @override
  String get presenceSaveFailed => 'Could not save your status. Try again.';

  @override
  String offerWaiting(String time) {
    return 'Waiting for acceptance · $time';
  }

  @override
  String get offerAccept => 'Accept';

  @override
  String get offerExpired => 'Offer expired';

  @override
  String get toastAccepted => 'Conversation accepted.';

  @override
  String get toastOfferNotYours => 'This offer is no longer yours.';

  @override
  String presenceDotLabel(String status) {
    return 'Presence: $status';
  }

  @override
  String get attachFile => 'Attach file';

  @override
  String get attachPhoto => 'Take photo';

  @override
  String get attachDisabled =>
      'Files can only be sent as a reply while the reply window is open.';

  @override
  String get voiceRecord => 'Record voice note';

  @override
  String get voiceSend => 'Send voice note';

  @override
  String get voiceCancel => 'Cancel recording';

  @override
  String get voiceRecording => 'Recording…';

  @override
  String get uploadingFile => 'Sending file…';

  @override
  String get mediaDownloading => 'Downloading media…';

  @override
  String get mediaUnavailable => 'Media unavailable';

  @override
  String get mediaScanPending => 'Checking antivirus…';

  @override
  String get mediaScanInfected => 'File blocked by the antivirus';

  @override
  String get mediaScanUnavailable => 'The file could not be scanned';

  @override
  String get mediaLoadFailed => 'Could not load the file.';

  @override
  String get mediaDownload => 'Download';

  @override
  String get mediaClose => 'Close';

  @override
  String get mediaPlay => 'Play';

  @override
  String get mediaPause => 'Pause';

  @override
  String get noticeStorageUnavailable =>
      'File storage is not available for this environment';

  @override
  String get noticeUploadFailed => 'Could not upload the file. Try again.';

  @override
  String noticeMediaTooLarge(String limit) {
    return 'The file is too large (limit $limit).';
  }

  @override
  String get noticeMicDenied =>
      'Microphone access was denied. Allow it in the browser to record.';

  @override
  String get noticeVoiceUnsupported =>
      'Voice recording is not available in this browser.';

  @override
  String get noticeFileInfected => 'File blocked by the antivirus.';

  @override
  String get noticeFileScanTooLarge => 'File too large.';

  @override
  String get noticeFileScanRejected => 'File rejected by the security check.';

  @override
  String get noticeScanUnavailable => 'Security check unavailable, try again.';

  @override
  String offlineBannerSynced(Object time) {
    return 'Offline · synced at $time';
  }

  @override
  String get offlineBannerNoSync => 'Offline';

  @override
  String get offlineOldData => 'Old data';

  @override
  String get offlineDisabledByAdmin =>
      'Offline mode disabled by the administrator';

  @override
  String get offlineGrantExpired =>
      'Offline grant expired. Reconnect to view conversations and send messages.';

  @override
  String get offlineGrantRevokedNotice =>
      'Offline grant revoked. Cached conversations and drafts were cleared.';

  @override
  String get offlineOtherTabNotice =>
      'Offline mode active in another tab or window';

  @override
  String get offlineActionDisabled => 'Requires connection';

  @override
  String get outboxQueued => 'Queued';

  @override
  String get outboxSending => 'Sending';

  @override
  String get outboxSent => 'Sent';

  @override
  String get outboxFailed => 'Failed';

  @override
  String get outboxRejected => 'Rejected';

  @override
  String get outboxWindowClosedReason =>
      'WhatsApp 24 h window expired — not sent';

  @override
  String get outboxSendAsNote => 'Send as note';

  @override
  String get outboxDismiss => 'Discard';

  @override
  String get outboxRetry => 'Retry';

  @override
  String noticeOutboxFull(int max) {
    return 'Outbox is full (limit $max). Reconnect before queuing more messages.';
  }

  @override
  String get outboxReasonGrantRevoked => 'Offline grant revoked';

  @override
  String get outboxReasonGrantExpired => 'Offline grant expired';

  @override
  String get outboxReasonGrantInvalid => 'Offline grant invalid';

  @override
  String get outboxReasonForbidden =>
      'Not allowed to send in this conversation';

  @override
  String get outboxReasonNotFound => 'Conversation not found';

  @override
  String get outboxReasonGeneric => 'Rejected by the server';

  @override
  String get signOutUnsentTitle => 'Sign out with unsent messages?';

  @override
  String signOutUnsentMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count unsent messages will be discarded',
      one: '1 unsent message will be discarded',
    );
    return '$_temp0';
  }

  @override
  String get offlineDevicesMenu => 'Offline devices';

  @override
  String get offlineDevicesTitle => 'Offline devices';

  @override
  String get offlineTabMine => 'My devices';

  @override
  String get offlineTabAll => 'All devices';

  @override
  String get offlineTabPolicy => 'Policy';

  @override
  String get offlineThisDevice => 'This device';

  @override
  String get offlineNoGrants => 'No offline devices registered.';

  @override
  String get offlineGrantStateActive => 'Active';

  @override
  String get offlineGrantStateExpired => 'Expired';

  @override
  String get offlineGrantStateRevoked => 'Revoked';

  @override
  String offlineGrantIssued(Object time) {
    return 'Issued: $time';
  }

  @override
  String offlineGrantExpires(Object time) {
    return 'Expires: $time';
  }

  @override
  String offlineGrantLastSeen(Object time) {
    return 'Last seen: $time';
  }

  @override
  String offlineGrantRejected(int count) {
    return 'Rejected: $count';
  }

  @override
  String get offlineGrantRevoke => 'Revoke';

  @override
  String get offlineGrantRevokeFailed => 'Could not revoke the device.';

  @override
  String get offlineSearchGrants => 'Search by user or device';

  @override
  String get offlineLoadFailed => 'Could not load offline devices.';

  @override
  String get offlinePolicyEnabled => 'Allow offline mode';

  @override
  String get offlinePolicyEnabledHelp =>
      'Disabling revokes every active offline grant of this environment.';

  @override
  String get offlinePolicyMaxConversations =>
      'Max cached conversations (1–200)';

  @override
  String get offlinePolicyMaxMessages =>
      'Max messages per conversation (10–500)';

  @override
  String get offlinePolicyGrantHours => 'Grant validity in hours (1–720)';

  @override
  String get offlinePolicyOutboxMax => 'Max queued outbox items (1–200)';

  @override
  String get offlinePolicySave => 'Save policy';

  @override
  String get offlinePolicySaved => 'Offline policy saved.';

  @override
  String get offlinePolicyInvalid => 'Check the limits entered.';

  @override
  String get offlinePolicyConflict =>
      'The policy changed elsewhere. Current values were reloaded.';

  @override
  String get offlinePolicySaveFailed => 'Could not save the policy.';
}
