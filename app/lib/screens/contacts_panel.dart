import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/r2_service.dart';

class ContactsPanel extends StatefulWidget {
  final AppSettings settings;
  final List<SavedContact> contacts;
  final ValueChanged<List<SavedContact>> onContactsUpdated;

  const ContactsPanel({
    super.key,
    required this.settings,
    required this.contacts,
    required this.onContactsUpdated,
  });

  @override
  State<ContactsPanel> createState() => _ContactsPanelState();
}

class _ContactsPanelState extends State<ContactsPanel> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _persist(List<SavedContact> updated) async {
    widget.onContactsUpdated(updated);
    setState(() => _saving = true);
    try {
      await const R2Service().saveContacts(updated);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Contacts saved to Cloud Storage.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Sync error: $e'),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addContact() async {
    final email = _emailCtrl.text.trim();
    if (email.isEmpty || !email.contains('@')) return;
    final updated = List<SavedContact>.from(widget.contacts)
      ..add(SavedContact(name: _nameCtrl.text.trim(), email: email));
    _nameCtrl.clear();
    _emailCtrl.clear();
    await _persist(updated);
  }

  Future<void> _deleteContact(int index) async {
    final updated = List<SavedContact>.from(widget.contacts)..removeAt(index);
    await _persist(updated);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Add Saved Contact',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: _nameCtrl,
                        decoration: const InputDecoration(labelText: 'Name (optional)'),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'Email address'),
                        onSubmitted: (_) => _addContact(),
                      ),
                      const SizedBox(height: 14),
                      ElevatedButton.icon(
                        onPressed: _saving ? null : _addContact,
                        icon: const Icon(Icons.person_add_outlined),
                        label: const Text('Save Contact'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Saved Contacts (${widget.contacts.length})',
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 12),
                      if (widget.contacts.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 20),
                          child: Center(
                            child: Text('No contacts saved yet.',
                                style: TextStyle(color: Colors.grey)),
                          ),
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: widget.contacts.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final c = widget.contacts[i];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                backgroundColor: cs.primary.withOpacity(0.15),
                                child: Icon(Icons.person_outline, color: cs.primary, size: 20),
                              ),
                              title: Text(c.name.isEmpty ? c.email : c.name),
                              subtitle: Text(c.email),
                              trailing: IconButton(
                                icon: Icon(Icons.delete_outline, color: cs.error),
                                onPressed: () => _deleteContact(i),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
