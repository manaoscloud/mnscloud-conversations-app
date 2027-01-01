// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppLocalizationsEs extends AppLocalizations {
  AppLocalizationsEs([String locale = 'es']) : super(locale);

  @override
  String get appName => 'MNSCloud Atendimento';

  @override
  String get language => 'Idioma';

  @override
  String get languageSystem => 'Idioma del sistema';

  @override
  String get languagePt => 'Português';

  @override
  String get languageEn => 'English';

  @override
  String get languageEs => 'Español';

  @override
  String get signOut => 'Salir';

  @override
  String signedInAs(String name) {
    return 'Conectado como $name';
  }

  @override
  String get checkingSession => 'Verificando su sesión…';

  @override
  String get redirectingToSignIn => 'Llevándolo al inicio de sesión…';

  @override
  String get sessionError =>
      'No se pudo cargar su sesión. Revise la conexión e inténtelo de nuevo.';

  @override
  String get noEnvironment =>
      'Su usuario no tiene un entorno con acceso a Conversaciones.';

  @override
  String get retry => 'Intentar de nuevo';

  @override
  String get close => 'Cerrar';

  @override
  String get cancel => 'Cancelar';

  @override
  String get environment => 'Entorno';

  @override
  String get tabMine => 'Mías';

  @override
  String get tabQueue => 'Cola';

  @override
  String get tabAll => 'Todas';

  @override
  String get searchHint => 'Buscar nombre, teléfono, correo o asunto';

  @override
  String get clearSearch => 'Borrar búsqueda';

  @override
  String get account => 'Cuenta';

  @override
  String get allAccounts => 'Todas las cuentas';

  @override
  String get emptyList => 'No hay conversaciones aquí.';

  @override
  String get selectConversation => 'Seleccione una conversación para empezar.';

  @override
  String get loadListFailed => 'No se pudieron cargar las conversaciones.';

  @override
  String get loadThreadFailed => 'No se pudieron cargar los mensajes.';

  @override
  String get loadOlder => 'Cargar mensajes anteriores';

  @override
  String get noMessages => 'Aún no hay mensajes.';

  @override
  String get visitor => 'Visitante';

  @override
  String get backToList => 'Volver a la lista';

  @override
  String get channelWhatsapp => 'WhatsApp';

  @override
  String get channelWebchat => 'Chat del sitio';

  @override
  String get channelInstagram => 'Instagram';

  @override
  String get channelMessenger => 'Messenger';

  @override
  String get channelTelegram => 'Telegram';

  @override
  String get channelEmail => 'Correo';

  @override
  String get channelInternal => 'Interno';

  @override
  String get channelOther => 'Canal';

  @override
  String get stateOpen => 'Abierta';

  @override
  String get statePending => 'Esperando al contacto';

  @override
  String get stateSnoozed => 'Pospuesta';

  @override
  String get stateResolved => 'Resuelta';

  @override
  String get ticketStatusOpen => 'Abierto';

  @override
  String get ticketStatusInProgress => 'En curso';

  @override
  String get ticketStatusPending => 'Pendiente';

  @override
  String get ticketStatusResolved => 'Resuelto';

  @override
  String get ticketStatusClosed => 'Cerrado';

  @override
  String get ticketStatusCanceled => 'Cancelado';

  @override
  String get ticketLabel => 'Ticket';

  @override
  String get ticketTransferTitle => 'Transferir ticket';

  @override
  String get transferTicket => 'Transferir ticket';

  @override
  String get destinationTeam => 'Sector de destino';

  @override
  String get optionalAttendant => 'Agente (opcional)';

  @override
  String get requiredNote => 'Nota obligatoria';

  @override
  String get requiredNoteError => 'La nota es obligatoria';

  @override
  String get conversationClosed => 'Conversación cerrada';

  @override
  String get ticketResolved => 'Ticket resuelto';

  @override
  String get resolveTicketAction => 'Resolver ticket';

  @override
  String get snapshotSaved => 'Retrato de la conversación guardado';

  @override
  String get snapshotAvailable => 'Retrato inmutable disponible';

  @override
  String ticketForwarded(String sector) {
    return 'Su ticket fue derivado al sector $sector.';
  }

  @override
  String get versionConflict => 'Conflicto de versión';

  @override
  String get ticketNotFound => 'Ticket no encontrado';

  @override
  String get ticketProtocolCopied => 'Protocolo copiado.';

  @override
  String get priorityLabel => 'Prioridad';

  @override
  String get priorityLow => 'Baja';

  @override
  String get priorityNormal => 'Normal';

  @override
  String get priorityHigh => 'Alta';

  @override
  String get priorityUrgent => 'Urgente';

  @override
  String get deliveryReceived => 'Recibido';

  @override
  String get deliveryQueued => 'Esperando envío';

  @override
  String get deliverySent => 'Enviado';

  @override
  String get deliveryDelivered => 'Entregado';

  @override
  String get deliveryRead => 'Leído';

  @override
  String get deliveryFailed => 'Falló';

  @override
  String get internalNote => 'Nota interna';

  @override
  String get modeReply => 'Responder';

  @override
  String get modeNote => 'Nota';

  @override
  String get composerHintReply =>
      'Escriba una respuesta (escriba / para respuestas rápidas)';

  @override
  String get composerHintNote =>
      'Escriba una nota interna, solo el equipo la ve';

  @override
  String get send => 'Enviar';

  @override
  String get quickReplies => 'Respuestas rápidas';

  @override
  String get noQuickReplies => 'No hay respuestas rápidas disponibles.';

  @override
  String get windowClosed =>
      'La ventana de respuesta de este canal está cerrada. Solo se pueden agregar notas internas.';

  @override
  String windowClosesAt(String time) {
    return 'La ventana de respuesta cierra a las $time';
  }

  @override
  String get windowWarning => 'La ventana de respuesta está por cerrar';

  @override
  String get windowClosedBadge => 'Ventana de respuesta cerrada';

  @override
  String get sendFailed =>
      'No se pudo enviar el mensaje. Toque enviar para intentarlo de nuevo.';

  @override
  String get windowClosedError =>
      'La ventana de respuesta está cerrada. Agregue una nota interna.';

  @override
  String get actionTake => 'Tomar';

  @override
  String get actionTransfer => 'Transferir';

  @override
  String get actionClose => 'Resolver';

  @override
  String get closeReasonLabel => 'Motivo';

  @override
  String get closeNoteLabel => 'Nota (opcional)';

  @override
  String get resolveTicketLabel => 'Resolver también el ticket';

  @override
  String get closedByAgent => 'Agente';

  @override
  String get closedByCustomer => 'Cliente';

  @override
  String get closedByInactivity => 'Inactividad';

  @override
  String get closedBySystem => 'Sistema';

  @override
  String reopenCount(int count) {
    return 'Reabierta $count veces';
  }

  @override
  String get actionReopen => 'Reabrir';

  @override
  String get actionSnooze => 'Posponer';

  @override
  String get actionContact => 'Datos del contacto';

  @override
  String get actionMore => 'Más acciones';

  @override
  String get toastTaken => 'La conversación ahora es suya.';

  @override
  String get toastClosed => 'Conversación resuelta.';

  @override
  String get toastReopened => 'Conversación reabierta.';

  @override
  String get toastSnoozed => 'Conversación pospuesta.';

  @override
  String get toastPriority => 'Prioridad cambiada.';

  @override
  String toastTransferred(String name) {
    return 'Conversación transferida a $name.';
  }

  @override
  String get actionFailed =>
      'No se pudo completar la acción. Inténtelo de nuevo.';

  @override
  String get conflictReloaded =>
      'Otra persona cambió esta conversación. Se recargó: revísela e inténtelo de nuevo.';

  @override
  String get transferTitle => 'Transferir conversación';

  @override
  String get transferSearch => 'Buscar persona o equipo';

  @override
  String get transferMembers => 'Personas';

  @override
  String get transferTeams => 'Equipos';

  @override
  String get noResults => 'No se encontró nada.';

  @override
  String get snoozeTitle => 'Posponer hasta';

  @override
  String get snooze1h => 'En 1 hora';

  @override
  String get snooze3h => 'En 3 horas';

  @override
  String get snoozeTomorrow => 'Mañana a las 08:00';

  @override
  String get snoozeNextWeek => 'Próximo lunes a las 08:00';

  @override
  String get snoozePick => 'Elegir fecha y hora';

  @override
  String snoozedUntil(String time) {
    return 'Pospuesta hasta $time';
  }

  @override
  String get contactPanel => 'Contacto';

  @override
  String get contactName => 'Nombre';

  @override
  String get contactPhone => 'Teléfono';

  @override
  String get contactEmail => 'Correo';

  @override
  String get contactChannel => 'Canal';

  @override
  String get contactAccount => 'Cuenta';

  @override
  String get contactAssignee => 'Asignada a';

  @override
  String get contactUnassigned => 'Sin responsable';

  @override
  String get contactCustomer => 'Cliente';

  @override
  String get contactCrmContact => 'Contacto del CRM';

  @override
  String get contactCrmLead => 'Lead del CRM';

  @override
  String get contactNoLinks => 'Sin vínculo con cliente o registro del CRM.';

  @override
  String get callContact => 'Llamar al contacto';

  @override
  String get minimizePanel => 'Minimizar';

  @override
  String get openInApp => 'Abrir en el App';

  @override
  String unreadSummaryTooltip(int mine, int queue) {
    return 'Mías sin leer: $mine · En la cola: $queue';
  }

  @override
  String get importantUpdate => 'Actualización importante';

  @override
  String get newVersion => 'Nueva versión disponible';

  @override
  String get updateNow => 'Actualizar ahora';

  @override
  String get updateAfterSending => 'Actualizar tras enviar';

  @override
  String get later => 'Más tarde';

  @override
  String get updateHelp =>
      'Hay una nueva versión lista. Actualice cuando no esté escribiendo un mensaje.';

  @override
  String get versionUnsupported =>
      'Esta versión de la app ya no es compatible. Actualice la app desde la tienda o con su administrador para continuar.';

  @override
  String get installApp => 'Instalar app';

  @override
  String get installIosSteps =>
      'En Safari, toca Compartir y luego \"Agregar a pantalla de inicio\".';

  @override
  String get alertsMenu => 'Alertas y notificaciones';

  @override
  String get alertsTitle => 'Alertas';

  @override
  String get notifStatusUnsupported =>
      'Este navegador no admite notificaciones push.';

  @override
  String get notifStatusNeedsInstall =>
      'En iPhone y iPad, las notificaciones solo funcionan con la app instalada en la pantalla de inicio. Toque Compartir y “Añadir a pantalla de inicio”, abra la app desde allí y vuelva a esta pantalla.';

  @override
  String get notifStatusDenied =>
      'Las notificaciones están bloqueadas en este navegador. Para activarlas, abra la configuración del sitio (candado junto a la dirección), permita Notificaciones y recargue la página.';

  @override
  String get notifStatusOff =>
      'Las notificaciones están desactivadas en este dispositivo.';

  @override
  String get notifStatusEnabling => 'Activando…';

  @override
  String get notifStatusActive => 'Notificaciones activas en este dispositivo.';

  @override
  String get notifEnable => 'Activar notificaciones';

  @override
  String get notifDisable => 'Desactivar en este dispositivo';

  @override
  String get notifRecheck => 'Comprobar de nuevo';

  @override
  String get notifDevices => 'Mis dispositivos';

  @override
  String get notifNoDevices => 'Ningún dispositivo registrado.';

  @override
  String get notifThisDevice => 'Este dispositivo';

  @override
  String get notifRevoke => 'Quitar dispositivo';

  @override
  String notifLastSeen(String date) {
    return 'Visto el $date';
  }

  @override
  String get notifPreferences => 'Qué avisar';

  @override
  String get notifPrefAssigned => 'Conversaciones asignadas a mí';

  @override
  String get notifPrefMentions => 'Menciones';

  @override
  String get notifSoon => 'Próximamente';

  @override
  String get notifPrefTransfers => 'Transferencias hacia mí';

  @override
  String get notifPrefTeamQueue =>
      'Cola del equipo (conversaciones nuevas sin responsable)';

  @override
  String get notifQuietHours => 'Horario silencioso';

  @override
  String get notifQuietStart => 'Inicio';

  @override
  String get notifQuietEnd => 'Fin';

  @override
  String get notifProblemLoad => 'No se pudieron cargar las notificaciones.';

  @override
  String get notifProblemEnable =>
      'No se pudieron activar las notificaciones. Inténtelo de nuevo.';

  @override
  String get notifProblemDisable =>
      'No se pudieron desactivar las notificaciones.';

  @override
  String get notifProblemRevoke => 'No se pudo quitar el dispositivo.';

  @override
  String get notifProblemPreferences =>
      'No se pudieron guardar las preferencias.';

  @override
  String get notifTimeZone => 'Zona horaria';

  @override
  String get notifProblemRevokedByAdmin =>
      'Este dispositivo fue desconectado por el administrador.';

  @override
  String get notifProblemDeviceLimit =>
      'Límite de dispositivos alcanzado. Quite un dispositivo de la lista e inténtelo de nuevo.';

  @override
  String get presenceTitle => 'Estado y preferencias';

  @override
  String get presenceStatusSection => 'Tu estado';

  @override
  String get presenceAvailable => 'Disponible';

  @override
  String get presenceBusy => 'Ocupado';

  @override
  String get presenceAway => 'Ausente';

  @override
  String get presenceOffline => 'Sin conexión';

  @override
  String presenceStatusChip(String status) {
    return 'Estado: $status';
  }

  @override
  String get mobileDuty => 'Guardia en el celular';

  @override
  String get mobileDutyHelp =>
      'Sigue recibiendo conversaciones nuevas con la app cerrada. Sin esto solo las recibes mientras esta pantalla está abierta.';

  @override
  String get capacityLabel => 'Capacidad';

  @override
  String capacityHelp(int open) {
    return 'Máximo de conversaciones abiertas a la vez ($open abiertas ahora).';
  }

  @override
  String get capacityDecrease => 'Disminuir capacidad';

  @override
  String get capacityIncrease => 'Aumentar capacidad';

  @override
  String get shiftEnds => 'Fin del turno';

  @override
  String get shiftEndsHelp => 'Después de esa hora tu estado pasa a Ausente.';

  @override
  String get shiftNone => 'Sin hora de término';

  @override
  String get shiftPick => 'Definir hora';

  @override
  String get shiftClear => 'Quitar';

  @override
  String get presenceLoadFailed => 'No se pudo cargar tu estado.';

  @override
  String get presenceSaveFailed =>
      'No se pudo guardar tu estado. Inténtalo de nuevo.';

  @override
  String offerWaiting(String time) {
    return 'Esperando aceptación · $time';
  }

  @override
  String get offerAccept => 'Aceptar';

  @override
  String get offerExpired => 'Oferta expirada';

  @override
  String get toastAccepted => 'Conversación aceptada.';

  @override
  String get toastOfferNotYours => 'Esta oferta ya no es tuya.';

  @override
  String presenceDotLabel(String status) {
    return 'Presencia: $status';
  }

  @override
  String get attachFile => 'Adjuntar archivo';

  @override
  String get attachPhoto => 'Tomar foto';

  @override
  String get attachDisabled =>
      'Los archivos solo se pueden enviar como respuesta mientras la ventana de respuesta está abierta.';

  @override
  String get voiceRecord => 'Grabar audio';

  @override
  String get voiceSend => 'Enviar audio';

  @override
  String get voiceCancel => 'Cancelar grabación';

  @override
  String get voiceRecording => 'Grabando…';

  @override
  String get uploadingFile => 'Enviando archivo…';

  @override
  String get mediaDownloading => 'Descargando medio…';

  @override
  String get mediaUnavailable => 'Medio no disponible';

  @override
  String get mediaScanPending => 'Verificando antivirus…';

  @override
  String get mediaScanInfected => 'Archivo bloqueado por el antivirus';

  @override
  String get mediaScanUnavailable => 'No se pudo analizar el archivo';

  @override
  String get mediaLoadFailed => 'No se pudo cargar el archivo.';

  @override
  String get mediaDownload => 'Descargar';

  @override
  String get mediaClose => 'Cerrar';

  @override
  String get mediaPlay => 'Reproducir';

  @override
  String get mediaPause => 'Pausar';

  @override
  String get noticeStorageUnavailable =>
      'El almacenamiento de archivos no está disponible para este entorno';

  @override
  String get noticeUploadFailed =>
      'No se pudo subir el archivo. Inténtalo de nuevo.';

  @override
  String noticeMediaTooLarge(String limit) {
    return 'El archivo es demasiado grande (límite de $limit).';
  }

  @override
  String get noticeMicDenied =>
      'Se denegó el acceso al micrófono. Permítelo en el navegador para grabar.';

  @override
  String get noticeVoiceUnsupported =>
      'La grabación de audio no está disponible en este navegador.';

  @override
  String get noticeFileInfected => 'Archivo bloqueado por el antivirus.';

  @override
  String get noticeFileScanTooLarge => 'Archivo demasiado grande.';

  @override
  String get noticeFileScanRejected =>
      'Archivo rechazado por la verificación de seguridad.';

  @override
  String get noticeScanUnavailable =>
      'Verificación de seguridad no disponible, inténtalo de nuevo.';

  @override
  String offlineBannerSynced(Object time) {
    return 'Sin conexión · sincronizado a las $time';
  }

  @override
  String get offlineBannerNoSync => 'Sin conexión';

  @override
  String get offlineOldData => 'Datos antiguos';

  @override
  String get offlineDisabledByAdmin =>
      'Modo sin conexión desactivado por el administrador';

  @override
  String get offlineGrantExpired =>
      'Autorización sin conexión expirada. Conéctate para ver conversaciones y enviar mensajes.';

  @override
  String get offlineGrantRevokedNotice =>
      'Autorización sin conexión revocada. Se limpiaron la caché local y los borradores.';

  @override
  String get offlineOtherTabNotice =>
      'Modo sin conexión activo en otra pestaña o ventana';

  @override
  String get offlineActionDisabled => 'Requiere conexión';

  @override
  String get outboxQueued => 'En cola';

  @override
  String get outboxSending => 'Enviando';

  @override
  String get outboxSent => 'Enviado';

  @override
  String get outboxFailed => 'Falló';

  @override
  String get outboxRejected => 'Rechazado';

  @override
  String get outboxWindowClosedReason =>
      'Ventana de 24 h de WhatsApp expirada — no enviada';

  @override
  String get outboxSendAsNote => 'Enviar como nota';

  @override
  String get outboxDismiss => 'Descartar';

  @override
  String get outboxRetry => 'Reintentar';

  @override
  String noticeOutboxFull(int max) {
    return 'Cola de envío llena (límite $max). Conéctate antes de encolar más mensajes.';
  }

  @override
  String get outboxReasonGrantRevoked => 'Autorización sin conexión revocada';

  @override
  String get outboxReasonGrantExpired => 'Autorización sin conexión expirada';

  @override
  String get outboxReasonGrantInvalid => 'Autorización sin conexión inválida';

  @override
  String get outboxReasonForbidden =>
      'Sin permiso para enviar en esta conversación';

  @override
  String get outboxReasonNotFound => 'Conversación no encontrada';

  @override
  String get outboxReasonGeneric => 'Rechazado por el servidor';

  @override
  String get signOutUnsentTitle => '¿Salir con mensajes sin enviar?';

  @override
  String signOutUnsentMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mensajes sin enviar se descartarán',
      one: '1 mensaje sin enviar se descartará',
    );
    return '$_temp0';
  }

  @override
  String get offlineDevicesMenu => 'Dispositivos sin conexión';

  @override
  String get offlineDevicesTitle => 'Dispositivos sin conexión';

  @override
  String get offlineTabMine => 'Mis dispositivos';

  @override
  String get offlineTabAll => 'Todos los dispositivos';

  @override
  String get offlineTabPolicy => 'Política';

  @override
  String get offlineThisDevice => 'Este dispositivo';

  @override
  String get offlineNoGrants => 'No hay dispositivos sin conexión registrados.';

  @override
  String get offlineGrantStateActive => 'Activo';

  @override
  String get offlineGrantStateExpired => 'Expirado';

  @override
  String get offlineGrantStateRevoked => 'Revocado';

  @override
  String offlineGrantIssued(Object time) {
    return 'Emitido: $time';
  }

  @override
  String offlineGrantExpires(Object time) {
    return 'Expira: $time';
  }

  @override
  String offlineGrantLastSeen(Object time) {
    return 'Último acceso: $time';
  }

  @override
  String offlineGrantRejected(int count) {
    return 'Rechazados: $count';
  }

  @override
  String get offlineGrantRevoke => 'Revocar';

  @override
  String get offlineGrantRevokeFailed => 'No se pudo revocar el dispositivo.';

  @override
  String get offlineSearchGrants => 'Buscar por usuario o dispositivo';

  @override
  String get offlineLoadFailed =>
      'No se pudieron cargar los dispositivos sin conexión.';

  @override
  String get offlinePolicyEnabled => 'Permitir modo sin conexión';

  @override
  String get offlinePolicyEnabledHelp =>
      'Desactivar revoca todas las autorizaciones activas de este entorno.';

  @override
  String get offlinePolicyMaxConversations =>
      'Máximo de conversaciones en caché (1–200)';

  @override
  String get offlinePolicyMaxMessages =>
      'Máximo de mensajes por conversación (10–500)';

  @override
  String get offlinePolicyGrantHours =>
      'Validez de la autorización en horas (1–720)';

  @override
  String get offlinePolicyOutboxMax =>
      'Máximo de elementos en la cola de envío (1–200)';

  @override
  String get offlinePolicySave => 'Guardar política';

  @override
  String get offlinePolicySaved => 'Política sin conexión guardada.';

  @override
  String get offlinePolicyInvalid => 'Verifica los límites ingresados.';

  @override
  String get offlinePolicyConflict =>
      'La política cambió en otro lugar. Se recargaron los valores actuales.';

  @override
  String get offlinePolicySaveFailed => 'No se pudo guardar la política.';
}
