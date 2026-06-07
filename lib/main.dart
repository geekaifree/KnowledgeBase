import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';

void main() => runApp(const KnowledgeBaseApp());

class KnowledgeBaseApp extends StatelessWidget {
  const KnowledgeBaseApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Knowledge Base',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF795548)), useMaterial3: true),
      home: const KnowledgeBaseHome(),
    );
  }
}

class Note {
  String id;
  String title;
  String content;
  List<String> tags;
  DateTime createdAt;
  DateTime updatedAt;

  Note({
    required this.id, required this.title, required this.content,
    required this.tags, required this.createdAt, required this.updatedAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id, 'title': title, 'content': content, 'tags': tags,
    'createdAt': createdAt.toIso8601String(), 'updatedAt': updatedAt.toIso8601String(),
  };

  factory Note.fromJson(Map<String, dynamic> json) => Note(
    id: json['id'] ?? '', title: json['title'] ?? '', content: json['content'] ?? '',
    tags: (json['tags'] as List?)?.cast<String>() ?? [],
    createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
    updatedAt: DateTime.tryParse(json['updatedAt'] ?? '') ?? DateTime.now(),
  );
}

class KnowledgeBaseHome extends StatefulWidget {
  const KnowledgeBaseHome({super.key});
  @override
  State<KnowledgeBaseHome> createState() => _KnowledgeBaseHomeState();
}

class _KnowledgeBaseHomeState extends State<KnowledgeBaseHome> {
  List<Note> _notes = [];
  List<Note> _filteredNotes = [];
  Note? _selectedNote;
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  final _tagsController = TextEditingController();
  final _searchController = TextEditingController();
  String? _selectedTagFilter;
  Set<String> _allTags = {};
  bool _showPreview = false;
  String _statusMessage = '';

  @override
  void initState() {
    super.initState();
    _loadNotes();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    _tagsController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  String get _dataDir => '${Platform.environment['HOME']}/Library/Application Support/KnowledgeBase';

  Future<void> _loadNotes() async {
    final file = File('$_dataDir/notes.json');
    if (await file.exists()) {
      try {
        final content = await file.readAsString();
        final List<dynamic> jsonList = jsonDecode(content);
        setState(() {
          _notes = jsonList.map((j) => Note.fromJson(j)).toList();
          _notes.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
          _updateAllTags();
          _applyFilter();
        });
      } catch (e) {
        setState(() => _statusMessage = 'Load failed: $e');
      }
    }
  }

  Future<void> _saveNotes() async {
    final dir = Directory(_dataDir);
    await dir.create(recursive: true);
    final file = File('$_dataDir/notes.json');
    final jsonList = _notes.map((n) => n.toJson()).toList();
    await file.writeAsString(const JsonEncoder.withIndent('  ').convert(jsonList));
  }

  void _updateAllTags() {
    _allTags.clear();
    for (var note in _notes) {
      _allTags.addAll(note.tags);
    }
  }

  Map<String, int> _getTagCounts() {
    final counts = <String, int>{};
    for (var note in _notes) {
      for (var tag in note.tags) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    return counts;
  }

  void _applyFilter() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _filteredNotes = _notes.where((note) {
        final matchesSearch = query.isEmpty ||
            note.title.toLowerCase().contains(query) ||
            note.content.toLowerCase().contains(query) ||
            note.tags.any((t) => t.toLowerCase().contains(query));
        final matchesTag = _selectedTagFilter == null || note.tags.contains(_selectedTagFilter);
        return matchesSearch && matchesTag;
      }).toList();
    });
  }

  void _createNewNote() {
    final now = DateTime.now();
    final note = Note(id: now.millisecondsSinceEpoch.toString(), title: '', content: '', tags: [], createdAt: now, updatedAt: now);
    setState(() {
      _notes.insert(0, note);
      _selectedNote = note;
      _titleController.text = '';
      _contentController.text = '';
      _tagsController.text = '';
      _showPreview = false;
    });
  }

  void _selectNote(Note note) {
    setState(() {
      _selectedNote = note;
      _titleController.text = note.title;
      _contentController.text = note.content;
      _tagsController.text = note.tags.join(', ');
      _showPreview = false;
    });
  }

  Future<void> _saveCurrentNote() async {
    if (_selectedNote == null) return;
    final tags = _tagsController.text.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
    setState(() {
      _selectedNote!.title = _titleController.text.trim();
      _selectedNote!.content = _contentController.text;
      _selectedNote!.tags = tags;
      _selectedNote!.updatedAt = DateTime.now();
      _statusMessage = 'Saved: ${_selectedNote!.title}';
    });
    _updateAllTags();
    _applyFilter();
    await _saveNotes();
  }

  void _deleteNote(Note note) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Note'),
        content: Text('Delete "${note.title}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              setState(() {
                _notes.remove(note);
                if (_selectedNote == note) {
                  _selectedNote = null;
                  _titleController.clear();
                  _contentController.clear();
                  _tagsController.clear();
                }
                _statusMessage = 'Deleted';
              });
              _updateAllTags();
              _applyFilter();
              _saveNotes();
              Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportNote() async {
    if (_selectedNote == null) return;
    String? outputPath = await FilePicker.platform.saveFile(
      dialogTitle: 'Export Note',
      fileName: '${_selectedNote!.title.isEmpty ? "note" : _selectedNote!.title}.md',
      type: FileType.any,
    );
    if (outputPath == null) return;

    final buffer = StringBuffer();
    buffer.writeln('# ${_selectedNote!.title}');
    buffer.writeln();
    if (_selectedNote!.tags.isNotEmpty) {
      buffer.writeln('**Tags:** ${_selectedNote!.tags.join(", ")}');
      buffer.writeln();
    }
    buffer.writeln('**Created:** ${_selectedNote!.createdAt}');
    buffer.writeln('**Updated:** ${_selectedNote!.updatedAt}');
    buffer.writeln();
    buffer.writeln('---');
    buffer.writeln();
    buffer.writeln(_selectedNote!.content);

    try {
      await File(outputPath).writeAsString(buffer.toString());
      setState(() => _statusMessage = 'Exported: $outputPath');
    } catch (e) {
      setState(() => _statusMessage = 'Export failed: $e');
    }
  }

  Future<void> _importMarkdown() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['md', 'markdown', 'txt'],
      );
      if (result == null || result.files.isEmpty) return;
      final path = result.files.first.path;
      if (path == null) return;

      final file = File(path);
      if (!await file.exists()) return;

      final content = await file.readAsString();
      final fileName = result.files.first.name;
      final title = fileName.replaceAll(RegExp(r'\.(md|markdown|txt)$'), '');

      // Extract tags from markdown if present
      List<String> tags = [];
      String noteContent = content;
      final lines = content.split('\n');
      if (lines.isNotEmpty) {
        // Remove title header if it matches filename
        if (lines[0].startsWith('# ')) {
          noteContent = lines.skip(1).join('\n').trim();
        }
        // Extract tags line
        for (var line in lines) {
          if (line.startsWith('**Tags:**')) {
            final tagStr = line.replaceFirst('**Tags:**', '').trim();
            tags = tagStr.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty).toList();
            noteContent = noteContent.replaceAll(line, '').trim();
            break;
          }
        }
        // Clean up metadata lines
        noteContent = noteContent.replaceAllMapped(RegExp(r'^\*\*(Created|Updated):\*\*.*$', multiLine: true), (m) => '');
        noteContent = noteContent.replaceAll(RegExp(r'^---\s*$', multiLine: true), '');
        noteContent = noteContent.trim();
      }

      final now = DateTime.now();
      final note = Note(
        id: now.millisecondsSinceEpoch.toString(),
        title: title,
        content: noteContent,
        tags: tags,
        createdAt: now,
        updatedAt: now,
      );

      setState(() {
        _notes.insert(0, note);
        _selectedNote = note;
        _titleController.text = note.title;
        _contentController.text = note.content;
        _tagsController.text = note.tags.join(', ');
        _statusMessage = 'Imported: ${note.title}';
      });
      _updateAllTags();
      _applyFilter();
      await _saveNotes();
    } catch (e) {
      setState(() => _statusMessage = 'Import failed: $e');
    }
  }

  Widget _buildTagCloud() {
    final tagCounts = _getTagCounts();
    if (tagCounts.isEmpty) return const SizedBox.shrink();

    final sortedTags = tagCounts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Wrap(
        spacing: 4,
        runSpacing: 2,
        children: sortedTags.take(15).map((entry) {
          final isSelected = _selectedTagFilter == entry.key;
          return ActionChip(
            label: Text('${entry.key} (${entry.value})', style: TextStyle(
              fontSize: 10,
              color: isSelected ? Colors.white : const Color(0xFF795548),
            )),
            backgroundColor: isSelected ? const Color(0xFF795548) : const Color(0xFF795548).withAlpha(20),
            onPressed: () {
              setState(() {
                _selectedTagFilter = isSelected ? null : entry.key;
              });
              _applyFilter();
            },
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 0),
          );
        }).toList(),
      ),
    );
  }

  String _renderMarkdown(String text) {
    var result = text;
    result = result.replaceAllMapped(RegExp(r'^### (.+)$', multiLine: true), (m) => m.group(1)!.toUpperCase());
    result = result.replaceAllMapped(RegExp(r'^## (.+)$', multiLine: true), (m) => m.group(1)!.toUpperCase());
    result = result.replaceAllMapped(RegExp(r'^# (.+)$', multiLine: true), (m) => m.group(1)!.toUpperCase());
    result = result.replaceAllMapped(RegExp(r'\*\*(.+?)\*\*'), (m) => m.group(1)!);
    result = result.replaceAllMapped(RegExp(r'\*(.+?)\*'), (m) => m.group(1)!);
    result = result.replaceAllMapped(RegExp(r'```[\s\S]*?```'), (m) => '[code block]');
    result = result.replaceAllMapped(RegExp(r'`(.+?)`'), (m) => m.group(1)!);
    result = result.replaceAllMapped(RegExp(r'\[(.+?)\]\((.+?)\)'), (m) => '${m.group(1)} (${m.group(2)})');
    return result;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Knowledge Base (${_notes.length} notes)'),
        backgroundColor: const Color(0xFF795548),
        foregroundColor: Colors.white,
        actions: [
          IconButton(icon: const Icon(Icons.add), tooltip: 'New Note', onPressed: _createNewNote),
          IconButton(icon: const Icon(Icons.file_upload), tooltip: 'Import .md', onPressed: _importMarkdown),
          if (_selectedNote != null) ...[
            IconButton(icon: const Icon(Icons.save), tooltip: 'Save', onPressed: _saveCurrentNote),
            IconButton(icon: Icon(_showPreview ? Icons.edit : Icons.preview), tooltip: _showPreview ? 'Edit' : 'Preview',
              onPressed: () => setState(() => _showPreview = !_showPreview)),
            IconButton(icon: const Icon(Icons.file_download), tooltip: 'Export .md', onPressed: _exportNote),
          ],
        ],
      ),
      body: Row(
        children: [
          // Left: Notes list
          Container(
            width: 300,
            decoration: BoxDecoration(color: Colors.grey[50], border: Border(right: BorderSide(color: Colors.grey[300]!))),
            child: Column(
              children: [
                // Search
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: TextField(
                    controller: _searchController,
                    decoration: const InputDecoration(
                      hintText: 'Search notes...', prefixIcon: Icon(Icons.search),
                      border: OutlineInputBorder(), isDense: true,
                    ),
                    onChanged: (_) => _applyFilter(),
                  ),
                ),
                // Tag cloud
                _buildTagCloud(),
                // Notes list
                Expanded(
                  child: _filteredNotes.isEmpty
                      ? Center(child: Text(_notes.isEmpty ? 'Click + to create first note' : 'No matching notes',
                          style: TextStyle(color: Colors.grey[600])))
                      : ListView.builder(
                          itemCount: _filteredNotes.length,
                          itemBuilder: (context, index) {
                            final note = _filteredNotes[index];
                            final isSelected = _selectedNote == note;
                            return Card(
                              margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              color: isSelected ? const Color(0xFF795548).withAlpha(25) : null,
                              child: ListTile(
                                title: Text(note.title.isEmpty ? '(Untitled)' : note.title,
                                  style: TextStyle(fontWeight: isSelected ? FontWeight.bold : FontWeight.normal),
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(note.content.isEmpty ? '(Empty)' : note.content,
                                      maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                                    if (note.tags.isNotEmpty)
                                      Wrap(spacing: 2, children: note.tags.map((t) => Chip(
                                        label: Text(t, style: const TextStyle(fontSize: 9)),
                                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        visualDensity: VisualDensity.compact, padding: EdgeInsets.zero,
                                      )).toList()),
                                  ],
                                ),
                                isThreeLine: true,
                                onTap: () => _selectNote(note),
                                trailing: IconButton(icon: const Icon(Icons.delete, size: 18, color: Colors.red),
                                  onPressed: () => _deleteNote(note)),
                              ),
                            );
                          },
                        ),
                ),
                // Status
                if (_statusMessage.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.all(6), color: Colors.brown[50], width: double.infinity,
                    child: Text(_statusMessage, style: const TextStyle(fontSize: 11)),
                  ),
              ],
            ),
          ),
          // Right: Editor/Preview
          Expanded(
            child: _selectedNote == null
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.note_add, size: 64, color: Colors.grey[400]),
                        const SizedBox(height: 16),
                        Text('Select or create a note', style: TextStyle(color: Colors.grey[600], fontSize: 16)),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(12),
                        child: TextField(controller: _titleController,
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                          decoration: const InputDecoration(hintText: 'Note title', border: InputBorder.none)),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: TextField(controller: _tagsController,
                          decoration: const InputDecoration(
                            hintText: 'Tags (comma separated)', prefixIcon: Icon(Icons.tag),
                            border: OutlineInputBorder(), isDense: true)),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: _showPreview
                            ? Container(
                                padding: const EdgeInsets.all(16), color: Colors.white,
                                child: SingleChildScrollView(
                                  child: Text(_renderMarkdown(_contentController.text),
                                    style: const TextStyle(fontSize: 14, height: 1.6))))
                            : TextField(
                                controller: _contentController, maxLines: null, expands: true,
                                style: const TextStyle(fontSize: 14, height: 1.5),
                                decoration: const InputDecoration(
                                  hintText: 'Enter note content here (Markdown supported)...',
                                  border: InputBorder.none, contentPadding: EdgeInsets.all(12))),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
