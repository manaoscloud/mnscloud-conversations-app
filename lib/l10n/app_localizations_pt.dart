// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Portuguese (`pt`).
class AppLocalizationsPt extends AppLocalizations {
  AppLocalizationsPt([String locale = 'pt']) : super(locale);

  @override
  String get appName => 'MNSCloud Atendimento';

  @override
  String get language => 'Idioma';

  @override
  String get languageSystem => 'Idioma do sistema';

  @override
  String get languagePt => 'Português';

  @override
  String get languageEn => 'English';

  @override
  String get languageEs => 'Español';

  @override
  String get signOut => 'Sair';

  @override
  String signedInAs(String name) {
    return 'Conectado como $name';
  }

  @override
  String get checkingSession => 'Verificando sua sessão…';

  @override
  String get redirectingToSignIn => 'Levando você para o login…';

  @override
  String get sessionError =>
      'Não foi possível carregar sua sessão. Verifique a conexão e tente novamente.';

  @override
  String get noEnvironment =>
      'Seu usuário não tem ambiente com acesso a Conversas.';

  @override
  String get retry => 'Tentar novamente';

  @override
  String get close => 'Fechar';

  @override
  String get cancel => 'Cancelar';

  @override
  String get environment => 'Ambiente';

  @override
  String get tabMine => 'Minhas';

  @override
  String get tabQueue => 'Fila';

  @override
  String get tabAll => 'Todas';

  @override
  String get searchHint => 'Buscar nome, telefone, e-mail ou assunto';

  @override
  String get clearSearch => 'Limpar busca';

  @override
  String get account => 'Conta';

  @override
  String get allAccounts => 'Todas as contas';

  @override
  String get emptyList => 'Nenhuma conversa aqui.';

  @override
  String get selectConversation => 'Selecione uma conversa para começar.';

  @override
  String get loadListFailed => 'Não foi possível carregar as conversas.';

  @override
  String get loadThreadFailed => 'Não foi possível carregar as mensagens.';

  @override
  String get loadOlder => 'Carregar mensagens anteriores';

  @override
  String get noMessages => 'Ainda não há mensagens.';

  @override
  String get visitor => 'Visitante';

  @override
  String get backToList => 'Voltar para a lista';

  @override
  String get channelWhatsapp => 'WhatsApp';

  @override
  String get channelWebchat => 'Chat do site';

  @override
  String get channelInstagram => 'Instagram';

  @override
  String get channelMessenger => 'Messenger';

  @override
  String get channelTelegram => 'Telegram';

  @override
  String get channelEmail => 'E-mail';

  @override
  String get channelInternal => 'Interno';

  @override
  String get channelOther => 'Canal';

  @override
  String get stateOpen => 'Aberta';

  @override
  String get statePending => 'Aguardando o contato';

  @override
  String get stateSnoozed => 'Adiada';

  @override
  String get stateResolved => 'Resolvida';

  @override
  String get ticketStatusOpen => 'Aberto';

  @override
  String get ticketStatusInProgress => 'Em atendimento';

  @override
  String get ticketStatusPending => 'Aguardando cliente';

  @override
  String get ticketStatusResolved => 'Resolvido';

  @override
  String get ticketStatusClosed => 'Fechado';

  @override
  String get ticketStatusCanceled => 'Cancelado';

  @override
  String get ticketLabel => 'Chamado';

  @override
  String get ticketTransferTitle => 'Transferir chamado';

  @override
  String get transferTicket => 'Transferir chamado';

  @override
  String get destinationTeam => 'Setor de destino';

  @override
  String get optionalAttendant => 'Atendente (opcional)';

  @override
  String get requiredNote => 'Nota obrigatória';

  @override
  String get requiredNoteError => 'A nota é obrigatória';

  @override
  String get conversationClosed => 'Conversa encerrada';

  @override
  String get ticketResolved => 'Chamado resolvido';

  @override
  String get resolveTicketAction => 'Resolver chamado';

  @override
  String get snapshotSaved => 'Retrato da conversa salvo';

  @override
  String get snapshotAvailable => 'Retrato imutável disponível';

  @override
  String ticketForwarded(String sector) {
    return 'Seu chamado foi encaminhado ao setor $sector.';
  }

  @override
  String get versionConflict => 'Conflito de versão';

  @override
  String get ticketNotFound => 'Chamado não encontrado';

  @override
  String get ticketProtocolCopied => 'Protocolo copiado.';

  @override
  String get priorityLabel => 'Prioridade';

  @override
  String get priorityLow => 'Baixa';

  @override
  String get priorityNormal => 'Normal';

  @override
  String get priorityHigh => 'Alta';

  @override
  String get priorityUrgent => 'Urgente';

  @override
  String get deliveryReceived => 'Recebida';

  @override
  String get deliveryQueued => 'Aguardando envio';

  @override
  String get deliverySent => 'Enviada';

  @override
  String get deliveryDelivered => 'Entregue';

  @override
  String get deliveryRead => 'Lida';

  @override
  String get deliveryFailed => 'Falhou';

  @override
  String get internalNote => 'Nota interna';

  @override
  String get modeReply => 'Responder';

  @override
  String get modeNote => 'Nota';

  @override
  String get composerHintReply =>
      'Escreva uma resposta (digite / para respostas rápidas)';

  @override
  String get composerHintNote => 'Escreva uma nota interna, só a equipe vê';

  @override
  String get send => 'Enviar';

  @override
  String get quickReplies => 'Respostas rápidas';

  @override
  String get noQuickReplies => 'Nenhuma resposta rápida disponível.';

  @override
  String get windowClosed =>
      'A janela de resposta deste canal está fechada. Só é possível adicionar notas internas.';

  @override
  String windowClosesAt(String time) {
    return 'A janela de resposta fecha às $time';
  }

  @override
  String get windowWarning => 'Janela de resposta perto de fechar';

  @override
  String get windowClosedBadge => 'Janela de resposta fechada';

  @override
  String get sendFailed =>
      'Não foi possível enviar a mensagem. Toque em enviar para tentar de novo.';

  @override
  String get windowClosedError =>
      'A janela de resposta está fechada. Adicione uma nota interna.';

  @override
  String get actionTake => 'Assumir';

  @override
  String get actionTransfer => 'Transferir';

  @override
  String get actionClose => 'Resolver';

  @override
  String get closeReasonLabel => 'Motivo';

  @override
  String get closeNoteLabel => 'Nota (opcional)';

  @override
  String get resolveTicketLabel => 'Resolver também o chamado';

  @override
  String get closedByAgent => 'Atendente';

  @override
  String get closedByCustomer => 'Cliente';

  @override
  String get closedByInactivity => 'Inatividade';

  @override
  String get closedBySystem => 'Sistema';

  @override
  String reopenCount(int count) {
    return 'Reaberta $count vezes';
  }

  @override
  String get actionReopen => 'Reabrir';

  @override
  String get actionSnooze => 'Adiar';

  @override
  String get actionContact => 'Dados do contato';

  @override
  String get actionMore => 'Mais ações';

  @override
  String get toastTaken => 'A conversa agora é sua.';

  @override
  String get toastClosed => 'Conversa resolvida.';

  @override
  String get toastReopened => 'Conversa reaberta.';

  @override
  String get toastSnoozed => 'Conversa adiada.';

  @override
  String get toastPriority => 'Prioridade alterada.';

  @override
  String toastTransferred(String name) {
    return 'Conversa transferida para $name.';
  }

  @override
  String get actionFailed =>
      'Não foi possível concluir a ação. Tente novamente.';

  @override
  String get conflictReloaded =>
      'Outra pessoa alterou esta conversa. Ela foi recarregada: confira e tente de novo.';

  @override
  String get transferTitle => 'Transferir conversa';

  @override
  String get transferSearch => 'Buscar pessoa ou equipe';

  @override
  String get transferMembers => 'Pessoas';

  @override
  String get transferTeams => 'Equipes';

  @override
  String get noResults => 'Nada encontrado.';

  @override
  String get snoozeTitle => 'Adiar até';

  @override
  String get snooze1h => 'Em 1 hora';

  @override
  String get snooze3h => 'Em 3 horas';

  @override
  String get snoozeTomorrow => 'Amanhã às 08:00';

  @override
  String get snoozeNextWeek => 'Próxima segunda às 08:00';

  @override
  String get snoozePick => 'Escolher data e hora';

  @override
  String snoozedUntil(String time) {
    return 'Adiada até $time';
  }

  @override
  String get contactPanel => 'Contato';

  @override
  String get contactName => 'Nome';

  @override
  String get contactPhone => 'Telefone';

  @override
  String get contactEmail => 'E-mail';

  @override
  String get contactChannel => 'Canal';

  @override
  String get contactAccount => 'Conta';

  @override
  String get contactAssignee => 'Atribuída a';

  @override
  String get contactUnassigned => 'Sem responsável';

  @override
  String get contactCustomer => 'Cliente';

  @override
  String get contactCrmContact => 'Contato do CRM';

  @override
  String get contactCrmLead => 'Lead do CRM';

  @override
  String get contactNoLinks => 'Sem vínculo com cliente ou registro do CRM.';

  @override
  String get callContact => 'Ligar para o contato';

  @override
  String get minimizePanel => 'Minimizar';

  @override
  String get openInApp => 'Abrir no App';

  @override
  String unreadSummaryTooltip(int mine, int queue) {
    return 'Minhas não lidas: $mine · Na fila: $queue';
  }

  @override
  String get importantUpdate => 'Atualização importante';

  @override
  String get newVersion => 'Nova versão disponível';

  @override
  String get updateNow => 'Atualizar agora';

  @override
  String get updateAfterSending => 'Atualizar após enviar';

  @override
  String get later => 'Depois';

  @override
  String get updateHelp =>
      'Uma nova versão está pronta. Atualize quando não estiver escrevendo uma mensagem.';

  @override
  String get versionUnsupported =>
      'Esta versão do app não é mais aceita. Atualize o app pela loja ou com o administrador para continuar.';

  @override
  String get installApp => 'Instalar app';

  @override
  String get installIosSteps =>
      'No Safari, toque em Compartilhar e depois em \"Adicionar à Tela de Início\".';

  @override
  String get alertsMenu => 'Alertas e notificações';

  @override
  String get alertsTitle => 'Alertas';

  @override
  String get notifStatusUnsupported =>
      'Este navegador não oferece notificações push.';

  @override
  String get notifStatusNeedsInstall =>
      'No iPhone e no iPad, as notificações só funcionam com o app instalado na Tela de Início. Toque em Compartilhar e em “Adicionar à Tela de Início”, abra o app por lá e volte a esta tela.';

  @override
  String get notifStatusDenied =>
      'As notificações estão bloqueadas neste navegador. Para ativar, abra as configurações do site (cadeado ao lado do endereço), permita Notificações e recarregue a página.';

  @override
  String get notifStatusOff =>
      'As notificações estão desativadas neste aparelho.';

  @override
  String get notifStatusEnabling => 'Ativando…';

  @override
  String get notifStatusActive => 'Notificações ativas neste aparelho.';

  @override
  String get notifEnable => 'Ativar notificações';

  @override
  String get notifDisable => 'Desativar neste aparelho';

  @override
  String get notifRecheck => 'Verificar novamente';

  @override
  String get notifDevices => 'Meus aparelhos';

  @override
  String get notifNoDevices => 'Nenhum aparelho registrado.';

  @override
  String get notifThisDevice => 'Este aparelho';

  @override
  String get notifRevoke => 'Remover aparelho';

  @override
  String notifLastSeen(String date) {
    return 'Visto em $date';
  }

  @override
  String get notifPreferences => 'O que avisar';

  @override
  String get notifPrefAssigned => 'Conversas atribuídas a mim';

  @override
  String get notifPrefMentions => 'Menções';

  @override
  String get notifSoon => 'Em breve';

  @override
  String get notifPrefTransfers => 'Transferências para mim';

  @override
  String get notifPrefTeamQueue =>
      'Fila do time (conversas novas sem responsável)';

  @override
  String get notifQuietHours => 'Horário silencioso';

  @override
  String get notifQuietStart => 'Início';

  @override
  String get notifQuietEnd => 'Fim';

  @override
  String get notifProblemLoad => 'Não foi possível carregar as notificações.';

  @override
  String get notifProblemEnable =>
      'Não foi possível ativar as notificações. Tente novamente.';

  @override
  String get notifProblemDisable =>
      'Não foi possível desativar as notificações.';

  @override
  String get notifProblemRevoke => 'Não foi possível remover o aparelho.';

  @override
  String get notifProblemPreferences =>
      'Não foi possível salvar as preferências.';

  @override
  String get notifTimeZone => 'Fuso horário';

  @override
  String get notifProblemRevokedByAdmin =>
      'Este aparelho foi desconectado pelo administrador.';

  @override
  String get notifProblemDeviceLimit =>
      'Limite de aparelhos atingido. Remova um aparelho da lista e tente novamente.';

  @override
  String get presenceTitle => 'Status e preferências';

  @override
  String get presenceStatusSection => 'Seu status';

  @override
  String get presenceAvailable => 'Disponível';

  @override
  String get presenceBusy => 'Ocupado';

  @override
  String get presenceAway => 'Ausente';

  @override
  String get presenceOffline => 'Offline';

  @override
  String presenceStatusChip(String status) {
    return 'Status: $status';
  }

  @override
  String get mobileDuty => 'Plantão no celular';

  @override
  String get mobileDutyHelp =>
      'Continue recebendo novas conversas com o app fechado. Sem isso você só recebe enquanto esta tela está aberta.';

  @override
  String get capacityLabel => 'Capacidade';

  @override
  String capacityHelp(int open) {
    return 'Máximo de conversas abertas ao mesmo tempo ($open abertas agora).';
  }

  @override
  String get capacityDecrease => 'Diminuir capacidade';

  @override
  String get capacityIncrease => 'Aumentar capacidade';

  @override
  String get shiftEnds => 'Fim do turno';

  @override
  String get shiftEndsHelp =>
      'Depois desse horário seu status passa para Ausente.';

  @override
  String get shiftNone => 'Sem horário de término';

  @override
  String get shiftPick => 'Definir horário';

  @override
  String get shiftClear => 'Limpar';

  @override
  String get presenceLoadFailed => 'Não foi possível carregar seu status.';

  @override
  String get presenceSaveFailed =>
      'Não foi possível salvar seu status. Tente novamente.';

  @override
  String offerWaiting(String time) {
    return 'Aguardando aceite · $time';
  }

  @override
  String get offerAccept => 'Aceitar';

  @override
  String get offerExpired => 'Oferta expirada';

  @override
  String get toastAccepted => 'Conversa aceita.';

  @override
  String get toastOfferNotYours => 'Esta oferta não é mais sua.';

  @override
  String presenceDotLabel(String status) {
    return 'Presença: $status';
  }

  @override
  String get attachFile => 'Anexar arquivo';

  @override
  String get attachPhoto => 'Tirar foto';

  @override
  String get attachDisabled =>
      'Arquivos só podem ser enviados como resposta enquanto a janela de resposta está aberta.';

  @override
  String get voiceRecord => 'Gravar áudio';

  @override
  String get voiceSend => 'Enviar áudio';

  @override
  String get voiceCancel => 'Cancelar gravação';

  @override
  String get voiceRecording => 'Gravando…';

  @override
  String get uploadingFile => 'Enviando arquivo…';

  @override
  String get mediaDownloading => 'Baixando mídia…';

  @override
  String get mediaUnavailable => 'Mídia indisponível';

  @override
  String get mediaScanPending => 'Verificando antivírus…';

  @override
  String get mediaScanInfected => 'Arquivo bloqueado pelo antivírus';

  @override
  String get mediaScanUnavailable => 'Não foi possível verificar o arquivo';

  @override
  String get mediaLoadFailed => 'Não foi possível carregar o arquivo.';

  @override
  String get mediaDownload => 'Baixar';

  @override
  String get mediaClose => 'Fechar';

  @override
  String get mediaPlay => 'Reproduzir';

  @override
  String get mediaPause => 'Pausar';

  @override
  String get noticeStorageUnavailable =>
      'Armazenamento de arquivos não está disponível para este ambiente';

  @override
  String get noticeUploadFailed =>
      'Não foi possível enviar o arquivo. Tente novamente.';

  @override
  String noticeMediaTooLarge(String limit) {
    return 'O arquivo é grande demais (limite de $limit).';
  }

  @override
  String get noticeMicDenied =>
      'O acesso ao microfone foi negado. Permita no navegador para gravar.';

  @override
  String get noticeVoiceUnsupported =>
      'A gravação de áudio não está disponível neste navegador.';

  @override
  String get noticeFileInfected => 'Arquivo bloqueado pelo antivírus.';

  @override
  String get noticeFileScanTooLarge => 'Arquivo grande demais.';

  @override
  String get noticeFileScanRejected =>
      'Arquivo recusado pela verificação de segurança.';

  @override
  String get noticeScanUnavailable =>
      'Verificação de segurança indisponível, tente novamente.';

  @override
  String offlineBannerSynced(Object time) {
    return 'Offline · sincronizado às $time';
  }

  @override
  String get offlineBannerNoSync => 'Offline';

  @override
  String get offlineOldData => 'Dados antigos';

  @override
  String get offlineDisabledByAdmin => 'Offline desativado pelo administrador';

  @override
  String get offlineGrantExpired =>
      'Autorização offline expirada. Reconecte-se para ver conversas e enviar mensagens.';

  @override
  String get offlineGrantRevokedNotice =>
      'Autorização offline revogada. O cache local e os rascunhos foram limpos.';

  @override
  String get offlineOtherTabNotice =>
      'Modo offline ativo em outra aba ou janela';

  @override
  String get offlineActionDisabled => 'Requer conexão';

  @override
  String get outboxQueued => 'Na fila';

  @override
  String get outboxSending => 'Enviando';

  @override
  String get outboxSent => 'Enviado';

  @override
  String get outboxFailed => 'Falhou';

  @override
  String get outboxRejected => 'Recusado';

  @override
  String get outboxWindowClosedReason =>
      'Janela de 24 h do WhatsApp expirada — não enviada';

  @override
  String get outboxSendAsNote => 'Enviar como nota';

  @override
  String get outboxDismiss => 'Descartar';

  @override
  String get outboxRetry => 'Tentar novamente';

  @override
  String noticeOutboxFull(int max) {
    return 'Fila de envio cheia (limite $max). Aguarde a conexão para enfileirar mais mensagens.';
  }

  @override
  String get outboxReasonGrantRevoked => 'Autorização offline revogada';

  @override
  String get outboxReasonGrantExpired => 'Autorização offline expirada';

  @override
  String get outboxReasonGrantInvalid => 'Autorização offline inválida';

  @override
  String get outboxReasonForbidden =>
      'Sem permissão para enviar nesta conversa';

  @override
  String get outboxReasonNotFound => 'Conversa não encontrada';

  @override
  String get outboxReasonGeneric => 'Recusada pelo servidor';

  @override
  String get signOutUnsentTitle => 'Sair com mensagens não enviadas?';

  @override
  String signOutUnsentMessage(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count mensagens não enviadas serão descartadas',
      one: '1 mensagem não enviada será descartada',
    );
    return '$_temp0';
  }

  @override
  String get offlineDevicesMenu => 'Dispositivos offline';

  @override
  String get offlineDevicesTitle => 'Dispositivos offline';

  @override
  String get offlineTabMine => 'Meus dispositivos';

  @override
  String get offlineTabAll => 'Todos os dispositivos';

  @override
  String get offlineTabPolicy => 'Política';

  @override
  String get offlineThisDevice => 'Este dispositivo';

  @override
  String get offlineNoGrants => 'Nenhum dispositivo offline registrado.';

  @override
  String get offlineGrantStateActive => 'Ativo';

  @override
  String get offlineGrantStateExpired => 'Expirado';

  @override
  String get offlineGrantStateRevoked => 'Revogado';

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
    return 'Último acesso: $time';
  }

  @override
  String offlineGrantRejected(int count) {
    return 'Recusadas: $count';
  }

  @override
  String get offlineGrantRevoke => 'Revogar';

  @override
  String get offlineGrantRevokeFailed =>
      'Não foi possível revogar o dispositivo.';

  @override
  String get offlineSearchGrants => 'Buscar por usuário ou dispositivo';

  @override
  String get offlineLoadFailed =>
      'Não foi possível carregar os dispositivos offline.';

  @override
  String get offlinePolicyEnabled => 'Permitir modo offline';

  @override
  String get offlinePolicyEnabledHelp =>
      'Desativar revoga todas as autorizações ativas deste ambiente.';

  @override
  String get offlinePolicyMaxConversations =>
      'Máximo de conversas em cache (1–200)';

  @override
  String get offlinePolicyMaxMessages =>
      'Máximo de mensagens por conversa (10–500)';

  @override
  String get offlinePolicyGrantHours =>
      'Validade da autorização em horas (1–720)';

  @override
  String get offlinePolicyOutboxMax =>
      'Máximo de itens na fila de envio (1–200)';

  @override
  String get offlinePolicySave => 'Salvar política';

  @override
  String get offlinePolicySaved => 'Política offline salva.';

  @override
  String get offlinePolicyInvalid => 'Verifique os limites informados.';

  @override
  String get offlinePolicyConflict =>
      'A política foi alterada em outro lugar. Os valores atuais foram recarregados.';

  @override
  String get offlinePolicySaveFailed => 'Não foi possível salvar a política.';
}
