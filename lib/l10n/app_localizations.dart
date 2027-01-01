import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_es.dart';
import 'app_localizations_pt.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations? of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations);
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('es'),
    Locale('pt'),
  ];

  /// No description provided for @appName.
  ///
  /// In en, this message translates to:
  /// **'MNSCloud Atendimento'**
  String get appName;

  /// No description provided for @language.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In en, this message translates to:
  /// **'System language'**
  String get languageSystem;

  /// No description provided for @languagePt.
  ///
  /// In en, this message translates to:
  /// **'Português'**
  String get languagePt;

  /// No description provided for @languageEn.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get languageEn;

  /// No description provided for @languageEs.
  ///
  /// In en, this message translates to:
  /// **'Español'**
  String get languageEs;

  /// No description provided for @signOut.
  ///
  /// In en, this message translates to:
  /// **'Sign out'**
  String get signOut;

  /// No description provided for @signedInAs.
  ///
  /// In en, this message translates to:
  /// **'Signed in as {name}'**
  String signedInAs(String name);

  /// No description provided for @checkingSession.
  ///
  /// In en, this message translates to:
  /// **'Checking your session…'**
  String get checkingSession;

  /// No description provided for @redirectingToSignIn.
  ///
  /// In en, this message translates to:
  /// **'Taking you to sign in…'**
  String get redirectingToSignIn;

  /// No description provided for @sessionError.
  ///
  /// In en, this message translates to:
  /// **'Could not load your session. Check your connection and try again.'**
  String get sessionError;

  /// No description provided for @noEnvironment.
  ///
  /// In en, this message translates to:
  /// **'Your user has no environment with access to Conversations.'**
  String get noEnvironment;

  /// No description provided for @retry.
  ///
  /// In en, this message translates to:
  /// **'Try again'**
  String get retry;

  /// No description provided for @close.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get close;

  /// No description provided for @cancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get cancel;

  /// No description provided for @environment.
  ///
  /// In en, this message translates to:
  /// **'Environment'**
  String get environment;

  /// No description provided for @tabMine.
  ///
  /// In en, this message translates to:
  /// **'Mine'**
  String get tabMine;

  /// No description provided for @tabQueue.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get tabQueue;

  /// No description provided for @tabAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get tabAll;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search name, phone, e-mail or subject'**
  String get searchHint;

  /// No description provided for @clearSearch.
  ///
  /// In en, this message translates to:
  /// **'Clear search'**
  String get clearSearch;

  /// No description provided for @account.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get account;

  /// No description provided for @allAccounts.
  ///
  /// In en, this message translates to:
  /// **'All accounts'**
  String get allAccounts;

  /// No description provided for @emptyList.
  ///
  /// In en, this message translates to:
  /// **'No conversations here.'**
  String get emptyList;

  /// No description provided for @selectConversation.
  ///
  /// In en, this message translates to:
  /// **'Select a conversation to start.'**
  String get selectConversation;

  /// No description provided for @loadListFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the conversations.'**
  String get loadListFailed;

  /// No description provided for @loadThreadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the messages.'**
  String get loadThreadFailed;

  /// No description provided for @loadOlder.
  ///
  /// In en, this message translates to:
  /// **'Load older messages'**
  String get loadOlder;

  /// No description provided for @noMessages.
  ///
  /// In en, this message translates to:
  /// **'No messages yet.'**
  String get noMessages;

  /// No description provided for @visitor.
  ///
  /// In en, this message translates to:
  /// **'Visitor'**
  String get visitor;

  /// No description provided for @backToList.
  ///
  /// In en, this message translates to:
  /// **'Back to the list'**
  String get backToList;

  /// No description provided for @channelWhatsapp.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp'**
  String get channelWhatsapp;

  /// No description provided for @channelWebchat.
  ///
  /// In en, this message translates to:
  /// **'Web chat'**
  String get channelWebchat;

  /// No description provided for @channelInstagram.
  ///
  /// In en, this message translates to:
  /// **'Instagram'**
  String get channelInstagram;

  /// No description provided for @channelMessenger.
  ///
  /// In en, this message translates to:
  /// **'Messenger'**
  String get channelMessenger;

  /// No description provided for @channelTelegram.
  ///
  /// In en, this message translates to:
  /// **'Telegram'**
  String get channelTelegram;

  /// No description provided for @channelEmail.
  ///
  /// In en, this message translates to:
  /// **'E-mail'**
  String get channelEmail;

  /// No description provided for @channelInternal.
  ///
  /// In en, this message translates to:
  /// **'Internal'**
  String get channelInternal;

  /// No description provided for @channelOther.
  ///
  /// In en, this message translates to:
  /// **'Channel'**
  String get channelOther;

  /// No description provided for @stateOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get stateOpen;

  /// No description provided for @statePending.
  ///
  /// In en, this message translates to:
  /// **'Waiting for the contact'**
  String get statePending;

  /// No description provided for @stateSnoozed.
  ///
  /// In en, this message translates to:
  /// **'Snoozed'**
  String get stateSnoozed;

  /// No description provided for @stateResolved.
  ///
  /// In en, this message translates to:
  /// **'Resolved'**
  String get stateResolved;

  /// No description provided for @ticketStatusOpen.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get ticketStatusOpen;

  /// No description provided for @ticketStatusInProgress.
  ///
  /// In en, this message translates to:
  /// **'In progress'**
  String get ticketStatusInProgress;

  /// No description provided for @ticketStatusPending.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get ticketStatusPending;

  /// No description provided for @ticketStatusResolved.
  ///
  /// In en, this message translates to:
  /// **'Resolved'**
  String get ticketStatusResolved;

  /// No description provided for @ticketStatusClosed.
  ///
  /// In en, this message translates to:
  /// **'Closed'**
  String get ticketStatusClosed;

  /// No description provided for @ticketStatusCanceled.
  ///
  /// In en, this message translates to:
  /// **'Canceled'**
  String get ticketStatusCanceled;

  /// No description provided for @ticketLabel.
  ///
  /// In en, this message translates to:
  /// **'Ticket'**
  String get ticketLabel;

  /// No description provided for @ticketTransferTitle.
  ///
  /// In en, this message translates to:
  /// **'Transfer ticket'**
  String get ticketTransferTitle;

  /// No description provided for @transferTicket.
  ///
  /// In en, this message translates to:
  /// **'Transfer ticket'**
  String get transferTicket;

  /// No description provided for @destinationTeam.
  ///
  /// In en, this message translates to:
  /// **'Destination team'**
  String get destinationTeam;

  /// No description provided for @optionalAttendant.
  ///
  /// In en, this message translates to:
  /// **'Attendant (optional)'**
  String get optionalAttendant;

  /// No description provided for @requiredNote.
  ///
  /// In en, this message translates to:
  /// **'Required note'**
  String get requiredNote;

  /// No description provided for @requiredNoteError.
  ///
  /// In en, this message translates to:
  /// **'The note is required'**
  String get requiredNoteError;

  /// No description provided for @conversationClosed.
  ///
  /// In en, this message translates to:
  /// **'Conversation closed'**
  String get conversationClosed;

  /// No description provided for @ticketResolved.
  ///
  /// In en, this message translates to:
  /// **'Ticket resolved'**
  String get ticketResolved;

  /// No description provided for @resolveTicketAction.
  ///
  /// In en, this message translates to:
  /// **'Resolve ticket'**
  String get resolveTicketAction;

  /// No description provided for @snapshotSaved.
  ///
  /// In en, this message translates to:
  /// **'Conversation snapshot saved'**
  String get snapshotSaved;

  /// No description provided for @snapshotAvailable.
  ///
  /// In en, this message translates to:
  /// **'Immutable snapshot available'**
  String get snapshotAvailable;

  /// No description provided for @ticketForwarded.
  ///
  /// In en, this message translates to:
  /// **'Your ticket was forwarded to the {sector} department.'**
  String ticketForwarded(String sector);

  /// No description provided for @versionConflict.
  ///
  /// In en, this message translates to:
  /// **'Version conflict'**
  String get versionConflict;

  /// No description provided for @ticketNotFound.
  ///
  /// In en, this message translates to:
  /// **'Ticket not found'**
  String get ticketNotFound;

  /// No description provided for @ticketProtocolCopied.
  ///
  /// In en, this message translates to:
  /// **'Protocol copied.'**
  String get ticketProtocolCopied;

  /// No description provided for @priorityLabel.
  ///
  /// In en, this message translates to:
  /// **'Priority'**
  String get priorityLabel;

  /// No description provided for @priorityLow.
  ///
  /// In en, this message translates to:
  /// **'Low'**
  String get priorityLow;

  /// No description provided for @priorityNormal.
  ///
  /// In en, this message translates to:
  /// **'Normal'**
  String get priorityNormal;

  /// No description provided for @priorityHigh.
  ///
  /// In en, this message translates to:
  /// **'High'**
  String get priorityHigh;

  /// No description provided for @priorityUrgent.
  ///
  /// In en, this message translates to:
  /// **'Urgent'**
  String get priorityUrgent;

  /// No description provided for @deliveryReceived.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get deliveryReceived;

  /// No description provided for @deliveryQueued.
  ///
  /// In en, this message translates to:
  /// **'Waiting to send'**
  String get deliveryQueued;

  /// No description provided for @deliverySent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get deliverySent;

  /// No description provided for @deliveryDelivered.
  ///
  /// In en, this message translates to:
  /// **'Delivered'**
  String get deliveryDelivered;

  /// No description provided for @deliveryRead.
  ///
  /// In en, this message translates to:
  /// **'Read'**
  String get deliveryRead;

  /// No description provided for @deliveryFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get deliveryFailed;

  /// No description provided for @internalNote.
  ///
  /// In en, this message translates to:
  /// **'Internal note'**
  String get internalNote;

  /// No description provided for @modeReply.
  ///
  /// In en, this message translates to:
  /// **'Reply'**
  String get modeReply;

  /// No description provided for @modeNote.
  ///
  /// In en, this message translates to:
  /// **'Note'**
  String get modeNote;

  /// No description provided for @composerHintReply.
  ///
  /// In en, this message translates to:
  /// **'Write a reply (type / for quick replies)'**
  String get composerHintReply;

  /// No description provided for @composerHintNote.
  ///
  /// In en, this message translates to:
  /// **'Write an internal note, only the team sees it'**
  String get composerHintNote;

  /// No description provided for @send.
  ///
  /// In en, this message translates to:
  /// **'Send'**
  String get send;

  /// No description provided for @quickReplies.
  ///
  /// In en, this message translates to:
  /// **'Quick replies'**
  String get quickReplies;

  /// No description provided for @noQuickReplies.
  ///
  /// In en, this message translates to:
  /// **'No quick replies available.'**
  String get noQuickReplies;

  /// No description provided for @windowClosed.
  ///
  /// In en, this message translates to:
  /// **'The reply window of this channel is closed. Only internal notes are possible.'**
  String get windowClosed;

  /// No description provided for @windowClosesAt.
  ///
  /// In en, this message translates to:
  /// **'Reply window closes at {time}'**
  String windowClosesAt(String time);

  /// No description provided for @windowWarning.
  ///
  /// In en, this message translates to:
  /// **'Reply window closing soon'**
  String get windowWarning;

  /// No description provided for @windowClosedBadge.
  ///
  /// In en, this message translates to:
  /// **'Reply window closed'**
  String get windowClosedBadge;

  /// No description provided for @sendFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not send the message. Tap send to try again.'**
  String get sendFailed;

  /// No description provided for @windowClosedError.
  ///
  /// In en, this message translates to:
  /// **'The reply window is closed. Add an internal note instead.'**
  String get windowClosedError;

  /// No description provided for @actionTake.
  ///
  /// In en, this message translates to:
  /// **'Take'**
  String get actionTake;

  /// No description provided for @actionTransfer.
  ///
  /// In en, this message translates to:
  /// **'Transfer'**
  String get actionTransfer;

  /// No description provided for @actionClose.
  ///
  /// In en, this message translates to:
  /// **'Resolve'**
  String get actionClose;

  /// No description provided for @closeReasonLabel.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get closeReasonLabel;

  /// No description provided for @closeNoteLabel.
  ///
  /// In en, this message translates to:
  /// **'Note (optional)'**
  String get closeNoteLabel;

  /// No description provided for @resolveTicketLabel.
  ///
  /// In en, this message translates to:
  /// **'Also resolve the ticket'**
  String get resolveTicketLabel;

  /// No description provided for @closedByAgent.
  ///
  /// In en, this message translates to:
  /// **'Agent'**
  String get closedByAgent;

  /// No description provided for @closedByCustomer.
  ///
  /// In en, this message translates to:
  /// **'Customer'**
  String get closedByCustomer;

  /// No description provided for @closedByInactivity.
  ///
  /// In en, this message translates to:
  /// **'Inactivity'**
  String get closedByInactivity;

  /// No description provided for @closedBySystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get closedBySystem;

  /// No description provided for @reopenCount.
  ///
  /// In en, this message translates to:
  /// **'Reopened {count} times'**
  String reopenCount(int count);

  /// No description provided for @actionReopen.
  ///
  /// In en, this message translates to:
  /// **'Reopen'**
  String get actionReopen;

  /// No description provided for @actionSnooze.
  ///
  /// In en, this message translates to:
  /// **'Snooze'**
  String get actionSnooze;

  /// No description provided for @actionContact.
  ///
  /// In en, this message translates to:
  /// **'Contact details'**
  String get actionContact;

  /// No description provided for @actionMore.
  ///
  /// In en, this message translates to:
  /// **'More actions'**
  String get actionMore;

  /// No description provided for @toastTaken.
  ///
  /// In en, this message translates to:
  /// **'Conversation is now yours.'**
  String get toastTaken;

  /// No description provided for @toastClosed.
  ///
  /// In en, this message translates to:
  /// **'Conversation resolved.'**
  String get toastClosed;

  /// No description provided for @toastReopened.
  ///
  /// In en, this message translates to:
  /// **'Conversation reopened.'**
  String get toastReopened;

  /// No description provided for @toastSnoozed.
  ///
  /// In en, this message translates to:
  /// **'Conversation snoozed.'**
  String get toastSnoozed;

  /// No description provided for @toastPriority.
  ///
  /// In en, this message translates to:
  /// **'Priority changed.'**
  String get toastPriority;

  /// No description provided for @toastTransferred.
  ///
  /// In en, this message translates to:
  /// **'Conversation transferred to {name}.'**
  String toastTransferred(String name);

  /// No description provided for @actionFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not complete the action. Try again.'**
  String get actionFailed;

  /// No description provided for @conflictReloaded.
  ///
  /// In en, this message translates to:
  /// **'Someone else changed this conversation. It was reloaded: check it and try again.'**
  String get conflictReloaded;

  /// No description provided for @transferTitle.
  ///
  /// In en, this message translates to:
  /// **'Transfer conversation'**
  String get transferTitle;

  /// No description provided for @transferSearch.
  ///
  /// In en, this message translates to:
  /// **'Search a person or team'**
  String get transferSearch;

  /// No description provided for @transferMembers.
  ///
  /// In en, this message translates to:
  /// **'People'**
  String get transferMembers;

  /// No description provided for @transferTeams.
  ///
  /// In en, this message translates to:
  /// **'Teams'**
  String get transferTeams;

  /// No description provided for @noResults.
  ///
  /// In en, this message translates to:
  /// **'Nothing found.'**
  String get noResults;

  /// No description provided for @snoozeTitle.
  ///
  /// In en, this message translates to:
  /// **'Snooze until'**
  String get snoozeTitle;

  /// No description provided for @snooze1h.
  ///
  /// In en, this message translates to:
  /// **'In 1 hour'**
  String get snooze1h;

  /// No description provided for @snooze3h.
  ///
  /// In en, this message translates to:
  /// **'In 3 hours'**
  String get snooze3h;

  /// No description provided for @snoozeTomorrow.
  ///
  /// In en, this message translates to:
  /// **'Tomorrow at 08:00'**
  String get snoozeTomorrow;

  /// No description provided for @snoozeNextWeek.
  ///
  /// In en, this message translates to:
  /// **'Next Monday at 08:00'**
  String get snoozeNextWeek;

  /// No description provided for @snoozePick.
  ///
  /// In en, this message translates to:
  /// **'Pick date and time'**
  String get snoozePick;

  /// No description provided for @snoozedUntil.
  ///
  /// In en, this message translates to:
  /// **'Snoozed until {time}'**
  String snoozedUntil(String time);

  /// No description provided for @contactPanel.
  ///
  /// In en, this message translates to:
  /// **'Contact'**
  String get contactPanel;

  /// No description provided for @contactName.
  ///
  /// In en, this message translates to:
  /// **'Name'**
  String get contactName;

  /// No description provided for @contactPhone.
  ///
  /// In en, this message translates to:
  /// **'Phone'**
  String get contactPhone;

  /// No description provided for @contactEmail.
  ///
  /// In en, this message translates to:
  /// **'E-mail'**
  String get contactEmail;

  /// No description provided for @contactChannel.
  ///
  /// In en, this message translates to:
  /// **'Channel'**
  String get contactChannel;

  /// No description provided for @contactAccount.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get contactAccount;

  /// No description provided for @contactAssignee.
  ///
  /// In en, this message translates to:
  /// **'Assigned to'**
  String get contactAssignee;

  /// No description provided for @contactUnassigned.
  ///
  /// In en, this message translates to:
  /// **'Unassigned'**
  String get contactUnassigned;

  /// No description provided for @contactCustomer.
  ///
  /// In en, this message translates to:
  /// **'Customer'**
  String get contactCustomer;

  /// No description provided for @contactCrmContact.
  ///
  /// In en, this message translates to:
  /// **'CRM contact'**
  String get contactCrmContact;

  /// No description provided for @contactCrmLead.
  ///
  /// In en, this message translates to:
  /// **'CRM lead'**
  String get contactCrmLead;

  /// No description provided for @contactNoLinks.
  ///
  /// In en, this message translates to:
  /// **'Not linked to a customer or CRM record.'**
  String get contactNoLinks;

  /// No description provided for @callContact.
  ///
  /// In en, this message translates to:
  /// **'Call contact'**
  String get callContact;

  /// No description provided for @minimizePanel.
  ///
  /// In en, this message translates to:
  /// **'Minimize'**
  String get minimizePanel;

  /// No description provided for @openInApp.
  ///
  /// In en, this message translates to:
  /// **'Open in App'**
  String get openInApp;

  /// No description provided for @unreadSummaryTooltip.
  ///
  /// In en, this message translates to:
  /// **'Unread mine: {mine} · Waiting in queue: {queue}'**
  String unreadSummaryTooltip(int mine, int queue);

  /// No description provided for @importantUpdate.
  ///
  /// In en, this message translates to:
  /// **'Important update'**
  String get importantUpdate;

  /// No description provided for @newVersion.
  ///
  /// In en, this message translates to:
  /// **'New version available'**
  String get newVersion;

  /// No description provided for @updateNow.
  ///
  /// In en, this message translates to:
  /// **'Update now'**
  String get updateNow;

  /// No description provided for @updateAfterSending.
  ///
  /// In en, this message translates to:
  /// **'Update after sending'**
  String get updateAfterSending;

  /// No description provided for @later.
  ///
  /// In en, this message translates to:
  /// **'Later'**
  String get later;

  /// No description provided for @updateHelp.
  ///
  /// In en, this message translates to:
  /// **'A new version is ready. Update when you are not writing a message.'**
  String get updateHelp;

  /// No description provided for @versionUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This app version is no longer supported. Update the app from the store or with your administrator to continue.'**
  String get versionUnsupported;

  /// No description provided for @installApp.
  ///
  /// In en, this message translates to:
  /// **'Install app'**
  String get installApp;

  /// No description provided for @installIosSteps.
  ///
  /// In en, this message translates to:
  /// **'In Safari, tap Share and then \"Add to Home Screen\".'**
  String get installIosSteps;

  /// No description provided for @alertsMenu.
  ///
  /// In en, this message translates to:
  /// **'Alerts and notifications'**
  String get alertsMenu;

  /// No description provided for @alertsTitle.
  ///
  /// In en, this message translates to:
  /// **'Alerts'**
  String get alertsTitle;

  /// No description provided for @notifStatusUnsupported.
  ///
  /// In en, this message translates to:
  /// **'This browser does not support push notifications.'**
  String get notifStatusUnsupported;

  /// No description provided for @notifStatusNeedsInstall.
  ///
  /// In en, this message translates to:
  /// **'On iPhone and iPad, notifications only work with the app installed on the Home Screen. Tap Share and “Add to Home Screen”, open the app from there and come back to this screen.'**
  String get notifStatusNeedsInstall;

  /// No description provided for @notifStatusDenied.
  ///
  /// In en, this message translates to:
  /// **'Notifications are blocked in this browser. To turn them on, open the site settings (padlock next to the address), allow Notifications and reload the page.'**
  String get notifStatusDenied;

  /// No description provided for @notifStatusOff.
  ///
  /// In en, this message translates to:
  /// **'Notifications are off on this device.'**
  String get notifStatusOff;

  /// No description provided for @notifStatusEnabling.
  ///
  /// In en, this message translates to:
  /// **'Turning on…'**
  String get notifStatusEnabling;

  /// No description provided for @notifStatusActive.
  ///
  /// In en, this message translates to:
  /// **'Notifications are on for this device.'**
  String get notifStatusActive;

  /// No description provided for @notifEnable.
  ///
  /// In en, this message translates to:
  /// **'Turn on notifications'**
  String get notifEnable;

  /// No description provided for @notifDisable.
  ///
  /// In en, this message translates to:
  /// **'Turn off on this device'**
  String get notifDisable;

  /// No description provided for @notifRecheck.
  ///
  /// In en, this message translates to:
  /// **'Check again'**
  String get notifRecheck;

  /// No description provided for @notifDevices.
  ///
  /// In en, this message translates to:
  /// **'My devices'**
  String get notifDevices;

  /// No description provided for @notifNoDevices.
  ///
  /// In en, this message translates to:
  /// **'No registered devices.'**
  String get notifNoDevices;

  /// No description provided for @notifThisDevice.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get notifThisDevice;

  /// No description provided for @notifRevoke.
  ///
  /// In en, this message translates to:
  /// **'Remove device'**
  String get notifRevoke;

  /// No description provided for @notifLastSeen.
  ///
  /// In en, this message translates to:
  /// **'Last seen {date}'**
  String notifLastSeen(String date);

  /// No description provided for @notifPreferences.
  ///
  /// In en, this message translates to:
  /// **'What to notify'**
  String get notifPreferences;

  /// No description provided for @notifPrefAssigned.
  ///
  /// In en, this message translates to:
  /// **'Conversations assigned to me'**
  String get notifPrefAssigned;

  /// No description provided for @notifPrefMentions.
  ///
  /// In en, this message translates to:
  /// **'Mentions'**
  String get notifPrefMentions;

  /// No description provided for @notifSoon.
  ///
  /// In en, this message translates to:
  /// **'Coming soon'**
  String get notifSoon;

  /// No description provided for @notifPrefTransfers.
  ///
  /// In en, this message translates to:
  /// **'Transfers to me'**
  String get notifPrefTransfers;

  /// No description provided for @notifPrefTeamQueue.
  ///
  /// In en, this message translates to:
  /// **'Team queue (new unassigned conversations)'**
  String get notifPrefTeamQueue;

  /// No description provided for @notifQuietHours.
  ///
  /// In en, this message translates to:
  /// **'Quiet hours'**
  String get notifQuietHours;

  /// No description provided for @notifQuietStart.
  ///
  /// In en, this message translates to:
  /// **'Start'**
  String get notifQuietStart;

  /// No description provided for @notifQuietEnd.
  ///
  /// In en, this message translates to:
  /// **'End'**
  String get notifQuietEnd;

  /// No description provided for @notifProblemLoad.
  ///
  /// In en, this message translates to:
  /// **'Could not load notifications.'**
  String get notifProblemLoad;

  /// No description provided for @notifProblemEnable.
  ///
  /// In en, this message translates to:
  /// **'Could not turn on notifications. Try again.'**
  String get notifProblemEnable;

  /// No description provided for @notifProblemDisable.
  ///
  /// In en, this message translates to:
  /// **'Could not turn off notifications.'**
  String get notifProblemDisable;

  /// No description provided for @notifProblemRevoke.
  ///
  /// In en, this message translates to:
  /// **'Could not remove the device.'**
  String get notifProblemRevoke;

  /// No description provided for @notifProblemPreferences.
  ///
  /// In en, this message translates to:
  /// **'Could not save the preferences.'**
  String get notifProblemPreferences;

  /// No description provided for @notifTimeZone.
  ///
  /// In en, this message translates to:
  /// **'Time zone'**
  String get notifTimeZone;

  /// No description provided for @notifProblemRevokedByAdmin.
  ///
  /// In en, this message translates to:
  /// **'This device was disconnected by the administrator.'**
  String get notifProblemRevokedByAdmin;

  /// No description provided for @notifProblemDeviceLimit.
  ///
  /// In en, this message translates to:
  /// **'Device limit reached. Remove a device from the list and try again.'**
  String get notifProblemDeviceLimit;

  /// No description provided for @presenceTitle.
  ///
  /// In en, this message translates to:
  /// **'Status and preferences'**
  String get presenceTitle;

  /// No description provided for @presenceStatusSection.
  ///
  /// In en, this message translates to:
  /// **'Your status'**
  String get presenceStatusSection;

  /// No description provided for @presenceAvailable.
  ///
  /// In en, this message translates to:
  /// **'Available'**
  String get presenceAvailable;

  /// No description provided for @presenceBusy.
  ///
  /// In en, this message translates to:
  /// **'Busy'**
  String get presenceBusy;

  /// No description provided for @presenceAway.
  ///
  /// In en, this message translates to:
  /// **'Away'**
  String get presenceAway;

  /// No description provided for @presenceOffline.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get presenceOffline;

  /// No description provided for @presenceStatusChip.
  ///
  /// In en, this message translates to:
  /// **'Status: {status}'**
  String presenceStatusChip(String status);

  /// No description provided for @mobileDuty.
  ///
  /// In en, this message translates to:
  /// **'Mobile duty'**
  String get mobileDuty;

  /// No description provided for @mobileDutyHelp.
  ///
  /// In en, this message translates to:
  /// **'Keep receiving new conversations while the app is closed. Without it you only receive them while this screen is open.'**
  String get mobileDutyHelp;

  /// No description provided for @capacityLabel.
  ///
  /// In en, this message translates to:
  /// **'Capacity'**
  String get capacityLabel;

  /// No description provided for @capacityHelp.
  ///
  /// In en, this message translates to:
  /// **'Most open conversations you take at once ({open} open now).'**
  String capacityHelp(int open);

  /// No description provided for @capacityDecrease.
  ///
  /// In en, this message translates to:
  /// **'Decrease capacity'**
  String get capacityDecrease;

  /// No description provided for @capacityIncrease.
  ///
  /// In en, this message translates to:
  /// **'Increase capacity'**
  String get capacityIncrease;

  /// No description provided for @shiftEnds.
  ///
  /// In en, this message translates to:
  /// **'Shift ends at'**
  String get shiftEnds;

  /// No description provided for @shiftEndsHelp.
  ///
  /// In en, this message translates to:
  /// **'After this time your status becomes Away.'**
  String get shiftEndsHelp;

  /// No description provided for @shiftNone.
  ///
  /// In en, this message translates to:
  /// **'No end time'**
  String get shiftNone;

  /// No description provided for @shiftPick.
  ///
  /// In en, this message translates to:
  /// **'Set time'**
  String get shiftPick;

  /// No description provided for @shiftClear.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get shiftClear;

  /// No description provided for @presenceLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load your status.'**
  String get presenceLoadFailed;

  /// No description provided for @presenceSaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save your status. Try again.'**
  String get presenceSaveFailed;

  /// No description provided for @offerWaiting.
  ///
  /// In en, this message translates to:
  /// **'Waiting for acceptance · {time}'**
  String offerWaiting(String time);

  /// No description provided for @offerAccept.
  ///
  /// In en, this message translates to:
  /// **'Accept'**
  String get offerAccept;

  /// No description provided for @offerExpired.
  ///
  /// In en, this message translates to:
  /// **'Offer expired'**
  String get offerExpired;

  /// No description provided for @toastAccepted.
  ///
  /// In en, this message translates to:
  /// **'Conversation accepted.'**
  String get toastAccepted;

  /// No description provided for @toastOfferNotYours.
  ///
  /// In en, this message translates to:
  /// **'This offer is no longer yours.'**
  String get toastOfferNotYours;

  /// No description provided for @presenceDotLabel.
  ///
  /// In en, this message translates to:
  /// **'Presence: {status}'**
  String presenceDotLabel(String status);

  /// No description provided for @attachFile.
  ///
  /// In en, this message translates to:
  /// **'Attach file'**
  String get attachFile;

  /// No description provided for @attachPhoto.
  ///
  /// In en, this message translates to:
  /// **'Take photo'**
  String get attachPhoto;

  /// No description provided for @attachDisabled.
  ///
  /// In en, this message translates to:
  /// **'Files can only be sent as a reply while the reply window is open.'**
  String get attachDisabled;

  /// No description provided for @voiceRecord.
  ///
  /// In en, this message translates to:
  /// **'Record voice note'**
  String get voiceRecord;

  /// No description provided for @voiceSend.
  ///
  /// In en, this message translates to:
  /// **'Send voice note'**
  String get voiceSend;

  /// No description provided for @voiceCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel recording'**
  String get voiceCancel;

  /// No description provided for @voiceRecording.
  ///
  /// In en, this message translates to:
  /// **'Recording…'**
  String get voiceRecording;

  /// No description provided for @uploadingFile.
  ///
  /// In en, this message translates to:
  /// **'Sending file…'**
  String get uploadingFile;

  /// No description provided for @mediaDownloading.
  ///
  /// In en, this message translates to:
  /// **'Downloading media…'**
  String get mediaDownloading;

  /// No description provided for @mediaUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Media unavailable'**
  String get mediaUnavailable;

  /// No description provided for @mediaScanPending.
  ///
  /// In en, this message translates to:
  /// **'Checking antivirus…'**
  String get mediaScanPending;

  /// No description provided for @mediaScanInfected.
  ///
  /// In en, this message translates to:
  /// **'File blocked by the antivirus'**
  String get mediaScanInfected;

  /// No description provided for @mediaScanUnavailable.
  ///
  /// In en, this message translates to:
  /// **'The file could not be scanned'**
  String get mediaScanUnavailable;

  /// No description provided for @mediaLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load the file.'**
  String get mediaLoadFailed;

  /// No description provided for @mediaDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get mediaDownload;

  /// No description provided for @mediaClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get mediaClose;

  /// No description provided for @mediaPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get mediaPlay;

  /// No description provided for @mediaPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get mediaPause;

  /// No description provided for @noticeStorageUnavailable.
  ///
  /// In en, this message translates to:
  /// **'File storage is not available for this environment'**
  String get noticeStorageUnavailable;

  /// No description provided for @noticeUploadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not upload the file. Try again.'**
  String get noticeUploadFailed;

  /// No description provided for @noticeMediaTooLarge.
  ///
  /// In en, this message translates to:
  /// **'The file is too large (limit {limit}).'**
  String noticeMediaTooLarge(String limit);

  /// No description provided for @noticeMicDenied.
  ///
  /// In en, this message translates to:
  /// **'Microphone access was denied. Allow it in the browser to record.'**
  String get noticeMicDenied;

  /// No description provided for @noticeVoiceUnsupported.
  ///
  /// In en, this message translates to:
  /// **'Voice recording is not available in this browser.'**
  String get noticeVoiceUnsupported;

  /// No description provided for @noticeFileInfected.
  ///
  /// In en, this message translates to:
  /// **'File blocked by the antivirus.'**
  String get noticeFileInfected;

  /// No description provided for @noticeFileScanTooLarge.
  ///
  /// In en, this message translates to:
  /// **'File too large.'**
  String get noticeFileScanTooLarge;

  /// No description provided for @noticeFileScanRejected.
  ///
  /// In en, this message translates to:
  /// **'File rejected by the security check.'**
  String get noticeFileScanRejected;

  /// No description provided for @noticeScanUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Security check unavailable, try again.'**
  String get noticeScanUnavailable;

  /// No description provided for @offlineBannerSynced.
  ///
  /// In en, this message translates to:
  /// **'Offline · synced at {time}'**
  String offlineBannerSynced(Object time);

  /// No description provided for @offlineBannerNoSync.
  ///
  /// In en, this message translates to:
  /// **'Offline'**
  String get offlineBannerNoSync;

  /// No description provided for @offlineOldData.
  ///
  /// In en, this message translates to:
  /// **'Old data'**
  String get offlineOldData;

  /// No description provided for @offlineDisabledByAdmin.
  ///
  /// In en, this message translates to:
  /// **'Offline mode disabled by the administrator'**
  String get offlineDisabledByAdmin;

  /// No description provided for @offlineGrantExpired.
  ///
  /// In en, this message translates to:
  /// **'Offline grant expired. Reconnect to view conversations and send messages.'**
  String get offlineGrantExpired;

  /// No description provided for @offlineGrantRevokedNotice.
  ///
  /// In en, this message translates to:
  /// **'Offline grant revoked. Cached conversations and drafts were cleared.'**
  String get offlineGrantRevokedNotice;

  /// No description provided for @offlineOtherTabNotice.
  ///
  /// In en, this message translates to:
  /// **'Offline mode active in another tab or window'**
  String get offlineOtherTabNotice;

  /// No description provided for @offlineActionDisabled.
  ///
  /// In en, this message translates to:
  /// **'Requires connection'**
  String get offlineActionDisabled;

  /// No description provided for @outboxQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get outboxQueued;

  /// No description provided for @outboxSending.
  ///
  /// In en, this message translates to:
  /// **'Sending'**
  String get outboxSending;

  /// No description provided for @outboxSent.
  ///
  /// In en, this message translates to:
  /// **'Sent'**
  String get outboxSent;

  /// No description provided for @outboxFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get outboxFailed;

  /// No description provided for @outboxRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected'**
  String get outboxRejected;

  /// No description provided for @outboxWindowClosedReason.
  ///
  /// In en, this message translates to:
  /// **'WhatsApp 24 h window expired — not sent'**
  String get outboxWindowClosedReason;

  /// No description provided for @outboxSendAsNote.
  ///
  /// In en, this message translates to:
  /// **'Send as note'**
  String get outboxSendAsNote;

  /// No description provided for @outboxDismiss.
  ///
  /// In en, this message translates to:
  /// **'Discard'**
  String get outboxDismiss;

  /// No description provided for @outboxRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get outboxRetry;

  /// No description provided for @noticeOutboxFull.
  ///
  /// In en, this message translates to:
  /// **'Outbox is full (limit {max}). Reconnect before queuing more messages.'**
  String noticeOutboxFull(int max);

  /// No description provided for @outboxReasonGrantRevoked.
  ///
  /// In en, this message translates to:
  /// **'Offline grant revoked'**
  String get outboxReasonGrantRevoked;

  /// No description provided for @outboxReasonGrantExpired.
  ///
  /// In en, this message translates to:
  /// **'Offline grant expired'**
  String get outboxReasonGrantExpired;

  /// No description provided for @outboxReasonGrantInvalid.
  ///
  /// In en, this message translates to:
  /// **'Offline grant invalid'**
  String get outboxReasonGrantInvalid;

  /// No description provided for @outboxReasonForbidden.
  ///
  /// In en, this message translates to:
  /// **'Not allowed to send in this conversation'**
  String get outboxReasonForbidden;

  /// No description provided for @outboxReasonNotFound.
  ///
  /// In en, this message translates to:
  /// **'Conversation not found'**
  String get outboxReasonNotFound;

  /// No description provided for @outboxReasonGeneric.
  ///
  /// In en, this message translates to:
  /// **'Rejected by the server'**
  String get outboxReasonGeneric;

  /// No description provided for @signOutUnsentTitle.
  ///
  /// In en, this message translates to:
  /// **'Sign out with unsent messages?'**
  String get signOutUnsentTitle;

  /// No description provided for @signOutUnsentMessage.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 unsent message will be discarded} other{{count} unsent messages will be discarded}}'**
  String signOutUnsentMessage(int count);

  /// No description provided for @offlineDevicesMenu.
  ///
  /// In en, this message translates to:
  /// **'Offline devices'**
  String get offlineDevicesMenu;

  /// No description provided for @offlineDevicesTitle.
  ///
  /// In en, this message translates to:
  /// **'Offline devices'**
  String get offlineDevicesTitle;

  /// No description provided for @offlineTabMine.
  ///
  /// In en, this message translates to:
  /// **'My devices'**
  String get offlineTabMine;

  /// No description provided for @offlineTabAll.
  ///
  /// In en, this message translates to:
  /// **'All devices'**
  String get offlineTabAll;

  /// No description provided for @offlineTabPolicy.
  ///
  /// In en, this message translates to:
  /// **'Policy'**
  String get offlineTabPolicy;

  /// No description provided for @offlineThisDevice.
  ///
  /// In en, this message translates to:
  /// **'This device'**
  String get offlineThisDevice;

  /// No description provided for @offlineNoGrants.
  ///
  /// In en, this message translates to:
  /// **'No offline devices registered.'**
  String get offlineNoGrants;

  /// No description provided for @offlineGrantStateActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get offlineGrantStateActive;

  /// No description provided for @offlineGrantStateExpired.
  ///
  /// In en, this message translates to:
  /// **'Expired'**
  String get offlineGrantStateExpired;

  /// No description provided for @offlineGrantStateRevoked.
  ///
  /// In en, this message translates to:
  /// **'Revoked'**
  String get offlineGrantStateRevoked;

  /// No description provided for @offlineGrantIssued.
  ///
  /// In en, this message translates to:
  /// **'Issued: {time}'**
  String offlineGrantIssued(Object time);

  /// No description provided for @offlineGrantExpires.
  ///
  /// In en, this message translates to:
  /// **'Expires: {time}'**
  String offlineGrantExpires(Object time);

  /// No description provided for @offlineGrantLastSeen.
  ///
  /// In en, this message translates to:
  /// **'Last seen: {time}'**
  String offlineGrantLastSeen(Object time);

  /// No description provided for @offlineGrantRejected.
  ///
  /// In en, this message translates to:
  /// **'Rejected: {count}'**
  String offlineGrantRejected(int count);

  /// No description provided for @offlineGrantRevoke.
  ///
  /// In en, this message translates to:
  /// **'Revoke'**
  String get offlineGrantRevoke;

  /// No description provided for @offlineGrantRevokeFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not revoke the device.'**
  String get offlineGrantRevokeFailed;

  /// No description provided for @offlineSearchGrants.
  ///
  /// In en, this message translates to:
  /// **'Search by user or device'**
  String get offlineSearchGrants;

  /// No description provided for @offlineLoadFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not load offline devices.'**
  String get offlineLoadFailed;

  /// No description provided for @offlinePolicyEnabled.
  ///
  /// In en, this message translates to:
  /// **'Allow offline mode'**
  String get offlinePolicyEnabled;

  /// No description provided for @offlinePolicyEnabledHelp.
  ///
  /// In en, this message translates to:
  /// **'Disabling revokes every active offline grant of this environment.'**
  String get offlinePolicyEnabledHelp;

  /// No description provided for @offlinePolicyMaxConversations.
  ///
  /// In en, this message translates to:
  /// **'Max cached conversations (1–200)'**
  String get offlinePolicyMaxConversations;

  /// No description provided for @offlinePolicyMaxMessages.
  ///
  /// In en, this message translates to:
  /// **'Max messages per conversation (10–500)'**
  String get offlinePolicyMaxMessages;

  /// No description provided for @offlinePolicyGrantHours.
  ///
  /// In en, this message translates to:
  /// **'Grant validity in hours (1–720)'**
  String get offlinePolicyGrantHours;

  /// No description provided for @offlinePolicyOutboxMax.
  ///
  /// In en, this message translates to:
  /// **'Max queued outbox items (1–200)'**
  String get offlinePolicyOutboxMax;

  /// No description provided for @offlinePolicySave.
  ///
  /// In en, this message translates to:
  /// **'Save policy'**
  String get offlinePolicySave;

  /// No description provided for @offlinePolicySaved.
  ///
  /// In en, this message translates to:
  /// **'Offline policy saved.'**
  String get offlinePolicySaved;

  /// No description provided for @offlinePolicyInvalid.
  ///
  /// In en, this message translates to:
  /// **'Check the limits entered.'**
  String get offlinePolicyInvalid;

  /// No description provided for @offlinePolicyConflict.
  ///
  /// In en, this message translates to:
  /// **'The policy changed elsewhere. Current values were reloaded.'**
  String get offlinePolicyConflict;

  /// No description provided for @offlinePolicySaveFailed.
  ///
  /// In en, this message translates to:
  /// **'Could not save the policy.'**
  String get offlinePolicySaveFailed;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'es', 'pt'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'es':
      return AppLocalizationsEs();
    case 'pt':
      return AppLocalizationsPt();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
