import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../koda.dart';
import 'logo.dart';
import 'shell.dart';
import 'theme.dart';
import 'widgets/source_form.dart';

class KodaApp extends StatelessWidget {
  const KodaApp(this.koda, {super.key});
  final Koda koda;

  @override
  Widget build(BuildContext context) => KodaScope(
    koda: koda,
    child: MaterialApp(
      title: 'Koda',
      debugShowCheckedModeBanner: false,
      theme: kodaTheme(),
      home: AnnotatedRegion(
        value: SystemUiOverlayStyle.light.copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: KodaColors.surface,
        ),
        child: ListenableBuilder(
          listenable: koda.settings,
          builder: (context, _) => koda.settings.sourceUrl == null
              ? const _Welcome()
              : const Shell(),
        ),
      ),
    ),
  );
}

/// The first launch: Koda needs to know where the music is.
class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const KodaWordmark(size: 40),
                  const SizedBox(height: 32),
                  Text('Where is your music?', style: text.headlineSmall),
                  const SizedBox(height: 8),
                  Text(
                    'Enter the web address of the folder with your .m4a files. '
                    'You can change it later in Settings.',
                    style: text.bodyMedium!.copyWith(color: KodaColors.muted),
                  ),
                  const SizedBox(height: 24),
                  const SourceForm(action: 'Open folder'),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
