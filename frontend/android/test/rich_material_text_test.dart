import 'package:aristoteles_app/features/catalog/rich_material_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ekstraksi id video', () {
    test('youtube watch/embed/pendek', () {
      expect(youtubeIdFromUrl('https://www.youtube.com/watch?v=abc123XYZ_0'),
          'abc123XYZ_0');
      expect(youtubeIdFromUrl('https://www.youtube.com/embed/abc123XYZ_0'),
          'abc123XYZ_0');
      expect(youtubeIdFromUrl('https://youtu.be/abc123XYZ_0?t=42'),
          'abc123XYZ_0');
      expect(youtubeIdFromUrl('https://example.com/video'), isNull);
    });

    test('vimeo + embed url', () {
      expect(vimeoIdFromUrl('https://vimeo.com/123456'), '123456');
      expect(toEmbedUrl('https://youtu.be/abc123XYZ_0'),
          'https://www.youtube.com/embed/abc123XYZ_0');
      expect(toEmbedUrl('https://vimeo.com/123456'),
          'https://player.vimeo.com/video/123456');
      expect(toEmbedUrl('https://example.com/a.mp4'),
          'https://example.com/a.mp4');
    });
  });

  testWidgets('merender heading, paragraf bermark, list, dan kode',
      (tester) async {
    final doc = {
      'type': 'doc',
      'content': [
        {
          'type': 'heading',
          'attrs': {'level': 2},
          'content': [
            {'type': 'text', 'text': 'Judul Bab'},
          ],
        },
        {
          'type': 'paragraph',
          'content': [
            {'type': 'text', 'text': 'Teks '},
            {
              'type': 'text',
              'text': 'tebal',
              'marks': [
                {'type': 'bold'},
              ],
            },
            {'type': 'text', 'text': ' dan tautan.'},
          ],
        },
        {
          'type': 'bulletList',
          'content': [
            {
              'type': 'listItem',
              'content': [
                {
                  'type': 'paragraph',
                  'content': [
                    {'type': 'text', 'text': 'Poin satu'},
                  ],
                },
              ],
            },
          ],
        },
        {
          'type': 'codeBlock',
          'content': [
            {'type': 'text', 'text': 'print("halo")'},
          ],
        },
      ],
    };

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RichMaterialText(doc: doc, baseUrl: 'http://uji.invalid/api/v1'),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Judul Bab', findRichText: true), findsOneWidget);
    expect(find.textContaining('tebal', findRichText: true), findsWidgets);
    expect(find.text('Poin satu', findRichText: true), findsOneWidget);
    expect(find.textContaining('print("halo")'), findsWidgets);
  });

  testWidgets('embed video menampilkan tile pemutar', (tester) async {
    final doc = {
      'type': 'doc',
      'content': [
        {
          'type': 'videoEmbed',
          'attrs': {
            'src': 'https://www.youtube.com/watch?v=abc123XYZ_0',
            'title': 'Video Pengantar',
          },
        },
        {
          'type': 'pdfAttachment',
          'attrs': {
            'name': 'modul-1.pdf',
            'url': '/api/v1/files/9/content',
            'size': '1,2 MB',
          },
        },
      ],
    };

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RichMaterialText(doc: doc, baseUrl: 'http://uji.invalid/api/v1'),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Video Pengantar'), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow), findsWidgets);
    expect(find.text('modul-1.pdf'), findsOneWidget);
  });
}
