import 'package:flutter_test/flutter_test.dart';

import 'package:mnscloud_conversations_app/src/conversations/composer.dart';
import 'package:mnscloud_conversations_app/src/conversations/models.dart';
import 'package:mnscloud_conversations_app/src/conversations/presentation.dart';

void main() {
  test('parses a capability descriptor and keeps nullable limits nullable', () {
    final capabilities = ChannelCapabilities.fromJson({
      'text': true,
      'media': true,
      'documents': true,
      'maxMediaBytes': 8 * 1024 * 1024,
      'interactive': true,
      'deliveryReceipts': true,
      'readReceipts': true,
      'serviceWindowHours': 24,
    });

    expect(capabilities.media, isTrue);
    expect(capabilities.documents, isTrue);
    expect(capabilities.maxMediaBytes, 8 * 1024 * 1024);
    expect(capabilities.interactive, isTrue);
    expect(capabilities.serviceWindowHours, 24);
    expect(capabilities.markRead, isFalse);
  });

  test('malformed capabilities use conservative defaults', () {
    final capabilities = ChannelCapabilities.fromJson({
      'text': 'yes',
      'media': 'yes',
      'maxMediaBytes': 'not-a-number',
    });

    expect(capabilities.text, isTrue);
    expect(capabilities.media, isFalse);
    expect(capabilities.maxMediaBytes, isNull);
    expect(capabilities.interactive, isFalse);
    expect(capabilities.readReceipts, isFalse);
  });

  test('conversation parses channel capabilities from the API payload', () {
    final conversation = ConversationItem.fromJson({
      'CnvUUID': 'c1',
      'ChannelKind': 'messenger',
      'channelCapabilities': {'media': true, 'deliveryReceipts': true},
    });

    expect(conversation?.channelCapabilities?.media, isTrue);
    expect(conversation?.channelCapabilities?.deliveryReceipts, isTrue);
  });

  test('composer controls follow capabilities', () {
    // The endpoint is a best-effort supplement for older/test backends. A
    // missing descriptor must not remove controls that used to be available.
    expect(composerCanAttach(null), isTrue);
    expect(composerCanAttach(const ChannelCapabilities()), isFalse);
    expect(composerCanAttach(const ChannelCapabilities(media: true)), isTrue);
    expect(composerShowsInteractiveControls(null), isTrue);
    expect(
      composerShowsInteractiveControls(
        const ChannelCapabilities(interactive: true),
      ),
      isTrue,
    );
  });

  test(
    'receipt display never claims unsupported delivery or read receipts',
    () {
      const deliveryOnly = ChannelCapabilities(deliveryReceipts: true);
      const noReceipts = ChannelCapabilities();

      expect(
        deliveryForCapabilities(MessageDelivery.read, deliveryOnly),
        MessageDelivery.delivered,
      );
      expect(
        deliveryForCapabilities(MessageDelivery.delivered, noReceipts),
        MessageDelivery.sent,
      );
      expect(
        deliveryForCapabilities(MessageDelivery.read, null),
        MessageDelivery.read,
      );
      expect(
        deliveryForCapabilities(MessageDelivery.delivered, null),
        MessageDelivery.delivered,
      );
    },
  );
}
