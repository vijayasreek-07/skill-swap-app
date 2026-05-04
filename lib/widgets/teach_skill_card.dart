import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_generative_ai/google_generative_ai.dart';

// ── Model ────────────────────────────────────────────────────────
class TeachSkill {
  String name = '';
  List<String> categories = [];
  double experienceLevel = 1;
  int yearsOfExperience = 1;
  String description = '';

  String get levelLabel => ['Beginner', 'Intermediate', 'Expert'][experienceLevel.round().clamp(0, 2)];

  Map<String, dynamic> toMap() => {
    'name': name,
    'categories': categories,
    'level': levelLabel,
    'yearsOfExperience': yearsOfExperience,
    'description': description,
  };
}

// ── Card Widget ──────────────────────────────────────────────────
class TeachSkillCard extends StatefulWidget {
  final TeachSkill skill;
  final int index;
  final List<String> categories;
  final List<String> masterSkills;
  final String geminiKey;
  final VoidCallback onDelete;
  final VoidCallback onChanged;

  const TeachSkillCard({
    super.key,
    required this.skill,
    required this.index,
    required this.categories,
    required this.masterSkills,
    required this.geminiKey,
    required this.onDelete,
    required this.onChanged,
  });

  @override
  State<TeachSkillCard> createState() => _TeachSkillCardState();
}

class _TeachSkillCardState extends State<TeachSkillCard> {
  static const _purple = Color(0xFF6C63FF);
  static const _pink = Color(0xFFFF6584);

  late TextEditingController _nameCtrl;
  late TextEditingController _descCtrl;
  late TextEditingController _yearsCtrl;

  bool _showSuggestions = false;
  List<String> _filteredSkills = [];
  bool _isImproving = false;
  String _aiSuggestion = '';
  bool _showAiSuggestion = false;
  bool _isExpanded = true;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.skill.name);
    _descCtrl = TextEditingController(text: widget.skill.description);
    _yearsCtrl = TextEditingController(text: widget.skill.yearsOfExperience.toString());
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _yearsCtrl.dispose();
    super.dispose();
  }

  void _onNameChanged(String val) {
    widget.skill.name = val;
    widget.onChanged();
    if (val.length >= 2) {
      setState(() {
        _filteredSkills = widget.masterSkills
            .where((s) => s.toLowerCase().contains(val.toLowerCase()))
            .take(5)
            .toList();
        _showSuggestions = _filteredSkills.isNotEmpty;
      });
    } else {
      setState(() { _showSuggestions = false; _filteredSkills = []; });
    }
  }

  Future<void> _improveWithAI() async {
    final desc = _descCtrl.text.trim();
    if (desc.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Write a description first'), backgroundColor: Colors.red),
      );
      return;
    }
    setState(() { _isImproving = true; _showAiSuggestion = false; });
    try {
      final model = GenerativeModel(model: 'gemini-1.5-flash', apiKey: widget.geminiKey);
      final response = await model.generateContent([
        Content.text(
          'Rewrite this skill description to be more compelling for learners on a skill exchange app: "$desc". '
          'Keep it under 200 characters. No quotes, just plain text.',
        ),
      ]);
      final suggestion = response.text?.trim() ?? '';
      setState(() {
        _aiSuggestion = suggestion.isNotEmpty ? suggestion : desc;
        _isImproving = false;
        _showAiSuggestion = true;
      });
    } catch (_) {
      setState(() { _isImproving = false; });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('AI improvement failed. Try again.'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final levelLabels = ['Beginner', 'Intermediate', 'Expert'];
    final levelColors = [Colors.green, Colors.orange, Colors.red];
    final levelIdx = widget.skill.experienceLevel.round().clamp(0, 2);

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.25)),
      ),
      child: Column(
        children: [
          // Header
          GestureDetector(
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.08),
                borderRadius: BorderRadius.vertical(
                  top: const Radius.circular(20),
                  bottom: _isExpanded ? Radius.zero : const Radius.circular(20),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 32, height: 32,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(colors: [_purple, _pink]),
                      shape: BoxShape.circle,
                    ),
                    child: Center(
                      child: Text('${widget.index + 1}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      widget.skill.name.isNotEmpty ? widget.skill.name : 'New Skill',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                  ),
                  if (widget.skill.name.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: levelColors[levelIdx].withOpacity(0.2),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(levelLabels[levelIdx],
                          style: TextStyle(color: levelColors[levelIdx], fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                  const SizedBox(width: 8),
                  Icon(_isExpanded ? Icons.expand_less : Icons.expand_more, color: Colors.white70),
                  const SizedBox(width: 4),
                  GestureDetector(
                    onTap: widget.onDelete,
                    child: const Icon(Icons.close, color: Colors.white54, size: 20),
                  ),
                ],
              ),
            ),
          ),

          if (_isExpanded)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Skill name with autocomplete
                  Stack(
                    children: [
                      TextField(
                        controller: _nameCtrl,
                        onChanged: _onNameChanged,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          labelText: 'Skill Name *',
                          labelStyle: const TextStyle(color: Colors.white70),
                          prefixIcon: const Icon(Icons.star_outline, color: Colors.white70),
                          filled: true,
                          fillColor: Colors.white.withOpacity(0.1),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                        ),
                      ),
                      if (_showSuggestions)
                        Positioned(
                          top: 56, left: 0, right: 0,
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFF2A2060),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Column(
                              children: _filteredSkills.map((s) => ListTile(
                                dense: true,
                                title: Text(s, style: const TextStyle(color: Colors.white, fontSize: 13)),
                                leading: const Icon(Icons.search, color: Colors.white54, size: 16),
                                onTap: () {
                                  _nameCtrl.text = s;
                                  widget.skill.name = s;
                                  widget.onChanged();
                                  setState(() { _showSuggestions = false; });
                                },
                              )).toList(),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Categories multi-select
                  const Text('Categories', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: widget.categories.map((cat) {
                      final selected = widget.skill.categories.contains(cat);
                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            if (selected) widget.skill.categories.remove(cat);
                            else widget.skill.categories.add(cat);
                          });
                          widget.onChanged();
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: selected ? Colors.white : Colors.white.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: selected ? Colors.white : Colors.white30),
                          ),
                          child: Text(cat, style: TextStyle(
                            color: selected ? _purple : Colors.white70,
                            fontSize: 12, fontWeight: FontWeight.bold,
                          )),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 16),

                  // Experience level slider
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Experience Level', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.bold)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: levelColors[levelIdx].withOpacity(0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(levelLabels[levelIdx],
                            style: TextStyle(color: levelColors[levelIdx], fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                    ],
                  ),
                  SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      activeTrackColor: Colors.white,
                      inactiveTrackColor: Colors.white24,
                      thumbColor: Colors.white,
                      overlayColor: Colors.white24,
                      trackHeight: 4,
                    ),
                    child: Slider(
                      value: widget.skill.experienceLevel,
                      min: 0, max: 2, divisions: 2,
                      onChanged: (v) {
                        setState(() => widget.skill.experienceLevel = v);
                        widget.onChanged();
                      },
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: ['Beginner', 'Intermediate', 'Expert'].map((l) =>
                        Text(l, style: const TextStyle(color: Colors.white54, fontSize: 10))).toList(),
                  ),
                  const SizedBox(height: 16),

                  // Years of experience
                  Row(
                    children: [
                      const Expanded(
                        child: Text('Years of Experience', style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.bold)),
                      ),
                      SizedBox(
                        width: 80,
                        child: TextField(
                          controller: _yearsCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                          onChanged: (v) {
                            widget.skill.yearsOfExperience = int.tryParse(v) ?? 1;
                            widget.onChanged();
                          },
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: Colors.white.withOpacity(0.1),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                            contentPadding: const EdgeInsets.symmetric(vertical: 10),
                            suffixText: 'yrs',
                            suffixStyle: const TextStyle(color: Colors.white54, fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Description
                  TextField(
                    controller: _descCtrl,
                    maxLines: 3,
                    maxLength: 300,
                    onChanged: (v) {
                      widget.skill.description = v;
                      widget.onChanged();
                    },
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: InputDecoration(
                      labelText: 'Description',
                      labelStyle: const TextStyle(color: Colors.white70),
                      counterStyle: const TextStyle(color: Colors.white38, fontSize: 10),
                      filled: true,
                      fillColor: Colors.white.withOpacity(0.1),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Improve with AI button
                  SizedBox(
                    width: double.infinity,
                    height: 40,
                    child: OutlinedButton.icon(
                      onPressed: _isImproving ? null : _improveWithAI,
                      icon: _isImproving
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.amber))
                          : const Icon(Icons.auto_awesome, color: Colors.amber, size: 16),
                      label: Text(_isImproving ? 'Improving...' : 'Improve with AI',
                          style: const TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 13)),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.amber),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),

                  // AI suggestion
                  if (_showAiSuggestion) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.amber.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.amber.withOpacity(0.4)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(children: [
                            Icon(Icons.auto_awesome, color: Colors.amber, size: 14),
                            SizedBox(width: 6),
                            Text('AI Suggestion', style: TextStyle(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 12)),
                          ]),
                          const SizedBox(height: 6),
                          Text(_aiSuggestion, style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.4)),
                          const SizedBox(height: 8),
                          Row(children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () {
                                  _descCtrl.text = _aiSuggestion;
                                  widget.skill.description = _aiSuggestion;
                                  widget.onChanged();
                                  setState(() => _showAiSuggestion = false);
                                },
                                icon: const Icon(Icons.check, size: 14, color: Colors.greenAccent),
                                label: const Text('Accept', style: TextStyle(color: Colors.greenAccent, fontSize: 12)),
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(color: Colors.greenAccent),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  padding: const EdgeInsets.symmetric(vertical: 6),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _improveWithAI,
                                icon: const Icon(Icons.refresh, size: 14, color: Colors.white54),
                                label: const Text('Retry', style: TextStyle(color: Colors.white54, fontSize: 12)),
                                style: OutlinedButton.styleFrom(
                                  side: const BorderSide(color: Colors.white30),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  padding: const EdgeInsets.symmetric(vertical: 6),
                                ),
                              ),
                            ),
                          ]),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
