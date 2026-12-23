import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../../koda.dart';
import '../../library/library.dart';
import '../../library/listing.dart';
import '../layout.dart';
import '../theme.dart';

/// Asks for the music folder's address and checks it before accepting it, so a
/// typo can't replace an address that works.
class SourceForm extends StatefulWidget {
  const SourceForm({super.key, required this.action});
  final String action;

  @override
  State<SourceForm> createState() => _SourceFormState();
}

class _SourceFormState extends State<SourceForm> {
  final _address = TextEditingController();
  bool _filled = false;
  bool _checking = false;
  String? _error;
  String? _success;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    _address.text = '${context.koda.settings.sourceUrl ?? ''}';
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final koda = context.koda;
    setState(() {
      _checking = true;
      _error = null;
      _success = null;
    });
    String? error;
    String? success;
    final client = http.Client();
    try {
      final url = normalizeSourceUrl(_address.text);
      final files = await Library.fetchListing(client, url);
      if (!mounted) return;
      _address.text = '$url';
      success = 'Found ${countSongs(files.length)}';
      unawaited(koda.changeSource(url));
    } on FormatException catch (e) {
      error = e.message;
    } on LibraryException catch (e) {
      error = e.message;
    } finally {
      client.close();
    }
    if (!mounted) return;
    setState(() {
      _checking = false;
      _error = error;
      _success = success;
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: 'Folder address',
          child: TextField(
            controller: _address,
            enabled: !_checking,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.go,
            decoration: InputDecoration(
              hintText: 'https://example.com/music/',
              errorText: _error,
              errorMaxLines: 3,
            ),
            onSubmitted: (_) => unawaited(_submit()),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            FilledButton(
              onPressed: _checking ? null : () => unawaited(_submit()),
              child: Text(_checking ? 'Checking…' : widget.action),
            ),
            const SizedBox(width: 16),
            if (_success != null)
              Flexible(
                child: Text(
                  _success!,
                  style: text.bodyMedium!.copyWith(color: KodaColors.muted),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
