import 'package:http/http.dart' as http;
import 'dart:convert';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

void main() {
  runApp(const ZenithApp());
}

class OllamaService {
  OllamaService({this.model = 'qwen2.5:3b', String? baseUrl})
    : baseUrl = baseUrl ?? _resolveBaseUrl();

  final String model;
  final String baseUrl;

  Future<String> generateMentorAdvice({
    required StudentProfile profile,
    required List<Expense> expenses,
    required String question,
  }) async {
    final prompt = _buildPrompt(
      profile: profile,
      expenses: expenses,
      question: question,
    );

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/api/chat'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'model': model,
              'messages': [
                {'role': 'user', 'content': prompt},
              ],
              'stream': false,
              'options': {'temperature': 0.7, 'num_predict': 220},
            }),
          )
          .timeout(const Duration(seconds: 40));

      if (response.statusCode != 200) {
        return _fallbackAdvice();
      }

      final payload = jsonDecode(response.body) as Map<String, dynamic>;
      final messageMap = payload['message'] as Map<String, dynamic>?;
      final text = (messageMap?['content'] as String?)?.trim();

      if (text == null || text.isEmpty) {
        return _fallbackAdvice();
      }
      return _cleanResponse(text);
    } catch (_) {
      return _fallbackAdvice();
    }
  }

  String _buildPrompt({
    required StudentProfile profile,
    required List<Expense> expenses,
    required String question,
  }) {
    final recentExpenses = expenses
        .take(4)
        .map((expense) {
          return '${expense.title}: ${dollars(expense.amount)} (${expense.category})';
        })
        .join('; ');

    return '''
You are a warm student finance mentor. Give concise, practical advice in 2 short paragraphs max.
Student profile: ${profile.firstName} at ${profile.university}, major ${profile.major}, monthly budget ${dollars(profile.monthlyBudget)}, financial goal ${profile.financialGoal}.
Recent spending: $recentExpenses
User question: $question
''';
  }

  static String _resolveBaseUrl() {
    final envUrl = Platform.environment['OLLAMA_HOST']?.trim();
    if (envUrl != null && envUrl.isNotEmpty) {
      return envUrl.endsWith('/')
          ? envUrl.substring(0, envUrl.length - 1)
          : envUrl;
    }

    if (Platform.isAndroid) {
      return 'http://10.0.2.2:11434';
    }

    return 'http://127.0.0.1:11434';
  }

  static String _fallbackAdvice() {
    return 'I’m using the built-in guidance for now because the local Ollama server is not reachable. Start Ollama and ensure CoinCoach is available on your device to enable on-device answers.';
  }

  static String _cleanResponse(String response) {
    var cleaned = response.trim();
    cleaned = cleaned.replaceFirst(
      RegExp(r'^```(?:json|text)?\s*', dotAll: true),
      '',
    );
    cleaned = cleaned.replaceFirst(RegExp(r'\s*```\s*$', dotAll: true), '');
    cleaned = cleaned.replaceAll(
      RegExp(r'^\s*Assistant:\s*', multiLine: true),
      '',
    );
    cleaned = cleaned.replaceAll(RegExp(r'\n{3,}'), '\n\n');
    return cleaned;
  }
}

class ZenithApp extends StatelessWidget {
  const ZenithApp({super.key});

  @override
  Widget build(BuildContext context) {
    const slate = Color(0xFF0F172A);
    const mint = Color(0xFF10B981);

    return MaterialApp(
      title: 'Zenith AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF6F8FB),
        fontFamily: 'Inter',
        colorScheme: ColorScheme.fromSeed(
          seedColor: mint,
          brightness: Brightness.light,
          primary: mint,
          secondary: const Color(0xFF6366F1),
          surface: Colors.white,
        ),
        textTheme: const TextTheme(
          displaySmall: TextStyle(
            color: slate,
            fontWeight: FontWeight.w800,
            letterSpacing: 0,
          ),
          headlineMedium: TextStyle(
            color: slate,
            fontWeight: FontWeight.w800,
            letterSpacing: 0,
          ),
          titleLarge: TextStyle(
            color: slate,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
          titleMedium: TextStyle(
            color: slate,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
          bodyLarge: TextStyle(
            color: Color(0xFF334155),
            height: 1.35,
            letterSpacing: 0,
          ),
          bodyMedium: TextStyle(
            color: Color(0xFF475569),
            height: 1.3,
            letterSpacing: 0,
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFF8FAFC),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: mint, width: 1.6),
          ),
        ),
      ),
      home: const ZenithHomePage(),
    );
  }
}

class ZenithHomePage extends StatefulWidget {
  const ZenithHomePage({super.key});

  @override
  State<ZenithHomePage> createState() => _ZenithHomePageState();
}

class _ZenithHomePageState extends State<ZenithHomePage> {
  late Future<ZenithData> _dataFuture;
  StudentProfile? _profile;
  List<Expense> _expenses = [];
  List<BudgetCategory> _categories = [];
  List<ForecastItem> _forecast = [];
  List<Scholarship> _scholarships = [];
  List<MentorPrompt> _mentorPrompts = [];
  File? _dataFile;
  String _period = 'weekly';
  String? _activeMentorAnswer;
  bool _isGeneratingMentorAdvice = false;
  final TextEditingController _mentorInputController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _dataFuture = _loadData();
  }

  @override
  void dispose() {
    _mentorInputController.dispose();
    super.dispose();
  }

  Future<ZenithData> _loadData() async {
    final bundledRaw = await rootBundle.loadString('assets/zenith_data.json');
    final file = await _resolveDataFile();
    _dataFile = file;
    var raw = bundledRaw;

    if (file != null) {
      try {
        if (await file.exists()) {
          raw = await file.readAsString();
        } else {
          await file.writeAsString(_prettyJson(jsonDecode(bundledRaw)));
        }
      } catch (_) {
        raw = bundledRaw;
      }
    }

    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final data = ZenithData.fromJson(decoded);
    _profile = data.profile;
    _expenses = data.expenses;
    _categories = data.categories;
    _forecast = data.forecast;
    _scholarships = data.scholarships;
    _mentorPrompts = data.mentorPrompts;
    _activeMentorAnswer = data.mentorPrompts.isEmpty
        ? null
        : data.mentorPrompts.first.answer;
    return data;
  }

  Future<File?> _resolveDataFile() async {
    try {
      final directory = await getApplicationDocumentsDirectory().timeout(
        const Duration(seconds: 1),
      );
      return File('${directory.path}${Platform.pathSeparator}zenith_data.json');
    } catch (_) {
      return null;
    }
  }

  ZenithData _currentData() {
    return ZenithData(
      profile: _profile!,
      expenses: _expenses,
      categories: _categories,
      forecast: _forecast,
      scholarships: _scholarships,
      mentorPrompts: _mentorPrompts,
    );
  }

  Future<void> _saveData() async {
    if (_profile == null) {
      return;
    }

    final file = _dataFile ?? await _resolveDataFile();
    if (file == null) {
      throw const FileSystemException('Could not open zenith_data.json');
    }
    _dataFile = file;
    final contents = _prettyJson(_currentData().toJson());
    await file.writeAsString(contents);

    try {
      final assetFile = File('assets/zenith_data.json');
      if (await assetFile.exists()) {
        await assetFile.writeAsString(contents);
      }
    } catch (_) {
      // The bundled asset is read-only on installed builds; the app data file
      // above is the durable source of truth.
    }
  }

  void _persistData() {
    _saveData().catchError((_) {
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save Zenith data.')),
      );
    });
  }

  double get _weeklySpend {
    return _expenses
        .where((expense) => expense.period == 'weekly')
        .fold(0, (sum, expense) => sum + expense.amount);
  }

  double get _monthlySpend {
    return _categories.fold(0, (sum, category) => sum + category.spent);
  }

  double get _upcomingThirtyDays {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return _forecast
        .where((item) {
          final difference = item.dueDate.difference(today).inDays;
          return difference >= 0 && difference <= 30;
        })
        .fold(0, (sum, item) => sum + item.amount);
  }

  double get _safeToSpend {
    final profile = _profile;
    if (profile == null) {
      return 0;
    }
    return (profile.monthlyBudget - _monthlySpend - _upcomingThirtyDays)
        .clamp(0, double.infinity)
        .toDouble();
  }

  void _addExpense(Expense expense) {
    setState(() {
      _expenses = [expense, ..._expenses];
      _categories = _categories.map((category) {
        if (category.name != expense.category) {
          return category;
        }
        return category.copyWith(spent: category.spent + expense.amount);
      }).toList();
    });
    _persistData();
  }

  void _updateProfile(StudentProfile profile) {
    setState(() => _profile = profile);
    _persistData();
  }

  void _updateCategoryLimits(List<BudgetCategory> categories) {
    setState(() => _categories = categories);
    _persistData();
  }

  void _addForecastItem(ForecastItem item) {
    setState(() {
      _forecast = [item, ..._forecast]
        ..sort((left, right) => left.dueDate.compareTo(right.dueDate));
    });
    _persistData();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ZenithData>(
      future: _dataFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(child: CupertinoActivityIndicator(radius: 16)),
          );
        }

        if (snapshot.hasError || _profile == null) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Zenith could not load its finance data. Check assets/zenith_data.json.',
                  style: Theme.of(context).textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          );
        }

        final profile = _profile!;
        return Scaffold(
          appBar: AppBar(
            elevation: 0,
            backgroundColor: const Color(0xFFF6F8FB),
            titleSpacing: 20,
            title: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    CupertinoIcons.sparkles,
                    color: Color(0xFF10B981),
                    size: 19,
                  ),
                ),
                const SizedBox(width: 12),
                const Text(
                  'Zenith AI',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: FilledButton.icon(
                  onPressed: () => _showProfileSheet(context, profile),
                  icon: const Icon(CupertinoIcons.person_crop_circle, size: 18),
                  label: const Text('Profile'),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF0F172A),
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _showExpenseSheet(context),
            icon: const Icon(CupertinoIcons.plus),
            label: const Text('Add expense'),
            backgroundColor: const Color(0xFF10B981),
            foregroundColor: Colors.white,
          ),
          body: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 100),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1160),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _HeroPanel(
                        profile: profile,
                        safeToSpend: _safeToSpend,
                        savingsProgress: profile.savingsProgress,
                      ),
                      const SizedBox(height: 18),
                      _MetricGrid(
                        metrics: [
                          MetricData(
                            icon: CupertinoIcons.check_mark_circled,
                            label: 'Safe to spend',
                            value: dollars(_safeToSpend),
                            helper: 'After logged spending and 30-day alerts',
                            accent: const Color(0xFF10B981),
                          ),
                          MetricData(
                            icon: CupertinoIcons.money_dollar_circle,
                            label: 'Monthly budget',
                            value: dollars(profile.monthlyBudget),
                            helper: profile.incomeSource,
                            accent: const Color(0xFF6366F1),
                          ),
                          MetricData(
                            icon: CupertinoIcons.calendar_circle,
                            label: 'Upcoming costs',
                            value: dollars(_upcomingThirtyDays),
                            helper: 'Due in the next 30 days',
                            accent: const Color(0xFFF59E0B),
                          ),
                          MetricData(
                            icon: CupertinoIcons.flag,
                            label: 'Goal progress',
                            value:
                                '${(profile.savingsProgress * 100).round()}%',
                            helper: profile.financialGoal,
                            accent: const Color(0xFF06B6D4),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final wide = constraints.maxWidth >= 900;
                          final dashboard = _BudgetPanel(
                            categories: _categories,
                            onEditLimits: () => _showBudgetLimitsSheet(context),
                          );
                          final tracker = _SpendingPanel(
                            period: _period,
                            expenses: _expenses,
                            weeklySpend: _weeklySpend,
                            monthlySpend: _monthlySpend,
                            onPeriodChanged: (period) {
                              setState(() => _period = period);
                            },
                            onAddExpense: () => _showExpenseSheet(context),
                          );

                          if (!wide) {
                            return Column(
                              children: [
                                dashboard,
                                const SizedBox(height: 18),
                                tracker,
                              ],
                            );
                          }

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(child: dashboard),
                              const SizedBox(width: 18),
                              Expanded(child: tracker),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 18),
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final wide = constraints.maxWidth >= 900;
                          final mentor = _MentorPanel(
                            prompts: _mentorPrompts,
                            activeAnswer: _activeMentorAnswer,
                            isGenerating: _isGeneratingMentorAdvice,
                            controller: _mentorInputController,
                            onPromptSelected: (prompt) {
                              setState(() {
                                _activeMentorAnswer = 'Thinking...';
                                _isGeneratingMentorAdvice = true;
                              });
                              _askMentorQuestion(prompt.question);
                            },
                            onCustomPromptSubmitted: (question) {
                              final trimmed = question.trim();
                              if (trimmed.isEmpty) {
                                return;
                              }
                              setState(() {
                                _activeMentorAnswer = 'Thinking...';
                                _isGeneratingMentorAdvice = true;
                              });
                              _mentorInputController.clear();
                              _askMentorQuestion(trimmed);
                            },
                          );
                          final forecast = _ForecastPanel(
                            items: _forecast,
                            onAddCost: () => _showForecastSheet(context),
                          );

                          if (!wide) {
                            return Column(
                              children: [
                                mentor,
                                const SizedBox(height: 18),
                                forecast,
                              ],
                            );
                          }

                          return Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(flex: 5, child: mentor),
                              const SizedBox(width: 18),
                              Expanded(flex: 4, child: forecast),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 18),
                      _ScholarshipPanel(scholarships: _scholarships),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _askMentorQuestion(String question) async {
    final answer = await OllamaService().generateMentorAdvice(
      profile: _profile!,
      expenses: _expenses,
      question: question,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _activeMentorAnswer = answer;
      _isGeneratingMentorAdvice = false;
    });
  }

  void _showProfileSheet(BuildContext context, StudentProfile profile) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return _ProfileSheet(profile: profile, onSave: _updateProfile);
      },
    );
  }

  void _showExpenseSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return _ExpenseSheet(
          categories: _categories.map((category) => category.name).toList(),
          initialPeriod: _period,
          onSave: _addExpense,
        );
      },
    );
  }

  void _showBudgetLimitsSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return _BudgetLimitsSheet(
          categories: _categories,
          onSave: _updateCategoryLimits,
        );
      },
    );
  }

  void _showForecastSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return _ForecastSheet(onSave: _addForecastItem);
      },
    );
  }
}

class _HeroPanel extends StatelessWidget {
  const _HeroPanel({
    required this.profile,
    required this.safeToSpend,
    required this.savingsProgress,
  });

  final StudentProfile profile;
  final double safeToSpend;
  final double savingsProgress;

  @override
  Widget build(BuildContext context) {
    final hasProfile = profile.fullName.trim().isNotEmpty;
    final headline = hasProfile
        ? 'Hi ${profile.firstName}, your money has a calm plan today.'
        : 'Build your student money plan.';
    final detail = hasProfile
        ? '${profile.major} at ${profile.university}. Goal: ${profile.financialGoal}.'
        : 'Set your profile, category limits, and upcoming costs to keep your semester on track.';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.14),
            blurRadius: 30,
            offset: const Offset(0, 18),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SoftPill(
                text: 'Powered by CoinCoach',
                color: const Color(0xFF6366F1),
                foreground: Colors.white,
              ),
              const Spacer(),
              Text(
                '${profile.graduationYear}',
                style: const TextStyle(
                  color: Color(0xFF94A3B8),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            headline,
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
              color: Colors.white,
              fontSize: 32,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            detail,
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(color: const Color(0xFFCBD5E1)),
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _HeroStat(
                label: 'Safe balance',
                value: dollars(safeToSpend),
                icon: CupertinoIcons.shield_lefthalf_fill,
              ),
              _HeroStat(
                label: 'Saved',
                value: dollars(profile.savedAmount),
                icon: CupertinoIcons.arrow_up_right_circle,
              ),
              _HeroStat(
                label: 'GPA match',
                value: profile.gpa.toStringAsFixed(1),
                icon: CupertinoIcons.star_circle,
              ),
            ],
          ),
          const SizedBox(height: 22),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: savingsProgress,
              minHeight: 9,
              color: const Color(0xFF10B981),
              backgroundColor: Colors.white.withValues(alpha: 0.14),
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.metrics});

  final List<MetricData> metrics;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 560
            ? constraints.maxWidth >= 900
                  ? 4
                  : 2
            : 1;
        final spacing = 14.0;
        final width =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: metrics.map((metric) {
            return SizedBox(
              width: width,
              child: _MetricCard(metric: metric),
            );
          }).toList(),
        );
      },
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.metric});

  final MetricData metric;

  @override
  Widget build(BuildContext context) {
    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(metric.icon, color: metric.accent, size: 25),
          const SizedBox(height: 18),
          Text(
            metric.label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              metric.value,
              style: Theme.of(context).textTheme.headlineMedium,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            metric.helper,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _BudgetPanel extends StatelessWidget {
  const _BudgetPanel({required this.categories, required this.onEditLimits});

  final List<BudgetCategory> categories;
  final VoidCallback onEditLimits;

  @override
  Widget build(BuildContext context) {
    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: _PanelHeader(
                  title: 'Budget flow',
                  subtitle: 'Category health from the budget model',
                  icon: CupertinoIcons.chart_pie,
                ),
              ),
              IconButton.filled(
                onPressed: onEditLimits,
                icon: const Icon(CupertinoIcons.slider_horizontal_3),
                tooltip: 'Edit category limits',
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFF0F172A),
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ...categories.map((category) {
            return Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _BudgetRow(category: category),
            );
          }),
        ],
      ),
    );
  }
}

class _BudgetRow extends StatelessWidget {
  const _BudgetRow({required this.category});

  final BudgetCategory category;

  @override
  Widget build(BuildContext context) {
    final progress = category.allocated <= 0
        ? 0.0
        : (category.spent / category.allocated).clamp(0.0, 1.0).toDouble();
    final overBudget = category.spent > category.allocated;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: category.color,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                category.name,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontSize: 15),
              ),
            ),
            Text(
              '${dollars(category.spent)} / ${dollars(category.allocated)}',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: overBudget
                    ? const Color(0xFFDC2626)
                    : const Color(0xFF64748B),
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 9),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            value: progress,
            minHeight: 8,
            color: overBudget ? const Color(0xFFDC2626) : category.color,
            backgroundColor: const Color(0xFFE2E8F0),
          ),
        ),
      ],
    );
  }
}

class _SpendingPanel extends StatelessWidget {
  const _SpendingPanel({
    required this.period,
    required this.expenses,
    required this.weeklySpend,
    required this.monthlySpend,
    required this.onPeriodChanged,
    required this.onAddExpense,
  });

  final String period;
  final List<Expense> expenses;
  final double weeklySpend;
  final double monthlySpend;
  final ValueChanged<String> onPeriodChanged;
  final VoidCallback onAddExpense;

  @override
  Widget build(BuildContext context) {
    final visibleExpenses = expenses
        .where((expense) => expense.period == period)
        .toList();
    final spend = period == 'weekly' ? weeklySpend : monthlySpend;

    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: _PanelHeader(
                  title: 'Spending tracker',
                  subtitle: 'Switch views and log expenses quickly',
                  icon: CupertinoIcons.list_bullet_below_rectangle,
                ),
              ),
              IconButton.filled(
                onPressed: onAddExpense,
                icon: const Icon(CupertinoIcons.plus),
                tooltip: 'Add expense',
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _SegmentedTabs(
            value: period,
            onChanged: onPeriodChanged,
            options: const {'weekly': 'Weekly', 'monthly': 'Monthly'},
          ),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                dollars(spend),
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text(
                  'logged ${period == 'weekly' ? 'this week' : 'this month'}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: Column(
              key: ValueKey(period),
              children: visibleExpenses.isEmpty
                  ? [
                      const SizedBox(height: 12),
                      Text(
                        'No expenses yet.',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ]
                  : visibleExpenses.map((expense) {
                      return _ExpenseTile(expense: expense);
                    }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({required this.expense});

  final Expense expense;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: expense.flagged
                  ? const Color(0xFFFEF3C7)
                  : const Color(0xFFDCFCE7),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              expense.flagged
                  ? CupertinoIcons.exclamationmark_triangle
                  : CupertinoIcons.check_mark,
              color: expense.flagged
                  ? const Color(0xFFD97706)
                  : const Color(0xFF059669),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  expense.title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleMedium?.copyWith(fontSize: 15),
                ),
                const SizedBox(height: 3),
                Text(
                  '${expense.category} - ${shortDate(expense.date)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            dollars(expense.amount),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ],
      ),
    );
  }
}

class _MentorPanel extends StatelessWidget {
  const _MentorPanel({
    required this.prompts,
    required this.activeAnswer,
    required this.isGenerating,
    required this.controller,
    required this.onPromptSelected,
    required this.onCustomPromptSubmitted,
  });

  final List<MentorPrompt> prompts;
  final String? activeAnswer;
  final bool isGenerating;
  final TextEditingController controller;
  final ValueChanged<MentorPrompt> onPromptSelected;
  final ValueChanged<String> onCustomPromptSubmitted;

  @override
  Widget build(BuildContext context) {
    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PanelHeader(
            title: 'CoinCoach mentor',
            subtitle: 'Personalized guidance for student money choices',
            icon: CupertinoIcons.sparkles,
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: prompts.map((prompt) {
              return ActionChip(
                avatar: const Icon(CupertinoIcons.bolt_fill, size: 14),
                label: Text(prompt.question),
                onPressed: isGenerating ? null : () => onPromptSelected(prompt),
                backgroundColor: const Color(0xFFF1F5F9),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                labelStyle: const TextStyle(
                  color: Color(0xFF0F172A),
                  fontWeight: FontWeight.w700,
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: controller,
            minLines: 1,
            maxLines: 3,
            textInputAction: TextInputAction.send,
            onSubmitted: (value) => onCustomPromptSubmitted(value),
            decoration: InputDecoration(
              hintText: 'Ask the AI mentor anything about your budget...',
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: const BorderSide(
                  color: Color(0xFF6366F1),
                  width: 1.4,
                ),
              ),
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 12,
              ),
              suffixIcon: IconButton(
                onPressed: () => onCustomPromptSubmitted(controller.text),
                icon: const Icon(CupertinoIcons.paperplane_fill),
                tooltip: 'Send prompt',
              ),
            ),
          ),
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: const Color(0xFFEEF2FF),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFC7D2FE)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      CupertinoIcons.chat_bubble_2_fill,
                      size: 18,
                      color: Color(0xFF4F46E5),
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'CoinCoach says',
                      style: TextStyle(
                        color: Color(0xFF3730A3),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (isGenerating) ...[
                      const SizedBox(width: 10),
                      const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: Text(
                    activeAnswer ?? 'Choose a prompt to get advice.',
                    key: ValueKey(activeAnswer),
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      color: const Color(0xFF312E81),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ForecastPanel extends StatelessWidget {
  const _ForecastPanel({required this.items, required this.onAddCost});

  final List<ForecastItem> items;
  final VoidCallback onAddCost;

  @override
  Widget build(BuildContext context) {
    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: _PanelHeader(
                  title: 'Forecast',
                  subtitle: 'Upcoming student expenses to plan around',
                  icon: CupertinoIcons.calendar,
                ),
              ),
              IconButton.filled(
                onPressed: onAddCost,
                icon: const Icon(CupertinoIcons.calendar_badge_plus),
                tooltip: 'Add upcoming cost',
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFFF59E0B),
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          if (items.isEmpty)
            Text(
              'No upcoming costs yet.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
          ...items.map((item) {
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          style: Theme.of(
                            context,
                          ).textTheme.titleMedium?.copyWith(fontSize: 15),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${shortDate(item.dueDate)} - ${item.status}',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                  _SoftPill(
                    text: dollars(item.amount),
                    color: const Color(0xFFF59E0B),
                    foreground: const Color(0xFF78350F),
                    subtle: true,
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

class _ScholarshipPanel extends StatelessWidget {
  const _ScholarshipPanel({required this.scholarships});

  final List<Scholarship> scholarships;

  @override
  Widget build(BuildContext context) {
    return _SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PanelHeader(
            title: 'Scholarship matches',
            subtitle: 'Aid opportunities tailored to your profile',
            icon: CupertinoIcons.rosette,
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 900 ? 3 : 1;
              final spacing = 14.0;
              final width =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;

              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: scholarships.map((scholarship) {
                  return SizedBox(
                    width: width,
                    child: _ScholarshipCard(scholarship: scholarship),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _ScholarshipCard extends StatelessWidget {
  const _ScholarshipCard({required this.scholarship});

  final Scholarship scholarship;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SoftPill(
                text: '${scholarship.matchScore}% match',
                color: const Color(0xFF10B981),
                foreground: const Color(0xFF064E3B),
                subtle: true,
              ),
              const Spacer(),
              Text(
                dollars(scholarship.amount),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            scholarship.name,
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontSize: 18),
          ),
          const SizedBox(height: 6),
          Text(
            '${scholarship.provider} - due ${shortDate(scholarship.deadline)}',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 14),
          Text(
            scholarship.tip,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: const Color(0xFF334155)),
          ),
        ],
      ),
    );
  }
}

class _ProfileSheet extends StatefulWidget {
  const _ProfileSheet({required this.profile, required this.onSave});

  final StudentProfile profile;
  final ValueChanged<StudentProfile> onSave;

  @override
  State<_ProfileSheet> createState() => _ProfileSheetState();
}

class _ProfileSheetState extends State<_ProfileSheet> {
  late final TextEditingController _name;
  late final TextEditingController _university;
  late final TextEditingController _major;
  late final TextEditingController _income;
  late final TextEditingController _budget;
  late final TextEditingController _goal;
  late final TextEditingController _gradYear;

  @override
  void initState() {
    super.initState();
    final profile = widget.profile;
    _name = TextEditingController(text: profile.fullName);
    _university = TextEditingController(text: profile.university);
    _major = TextEditingController(text: profile.major);
    _income = TextEditingController(text: profile.incomeSource);
    _budget = TextEditingController(
      text: profile.monthlyBudget.toStringAsFixed(0),
    );
    _goal = TextEditingController(text: profile.financialGoal);
    _gradYear = TextEditingController(text: profile.graduationYear.toString());
  }

  @override
  void dispose() {
    _name.dispose();
    _university.dispose();
    _major.dispose();
    _income.dispose();
    _budget.dispose();
    _goal.dispose();
    _gradYear.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _BottomSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PanelHeader(
            title: 'Student profile',
            subtitle: 'Personalize Zenith around your semester',
            icon: CupertinoIcons.person_crop_circle,
          ),
          const SizedBox(height: 18),
          _SheetField(controller: _name, label: 'Full name'),
          _SheetField(controller: _university, label: 'University'),
          _SheetField(controller: _major, label: 'Major'),
          _SheetField(controller: _income, label: 'Income source'),
          Row(
            children: [
              Expanded(
                child: _SheetField(
                  controller: _budget,
                  label: 'Monthly budget',
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SheetField(
                  controller: _gradYear,
                  label: 'Graduation year',
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),
          _SheetField(controller: _goal, label: 'Financial goal', maxLines: 2),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                widget.onSave(
                  widget.profile.copyWith(
                    fullName: _name.text.trim().isEmpty
                        ? widget.profile.fullName
                        : _name.text.trim(),
                    university: _university.text.trim().isEmpty
                        ? widget.profile.university
                        : _university.text.trim(),
                    major: _major.text.trim().isEmpty
                        ? widget.profile.major
                        : _major.text.trim(),
                    incomeSource: _income.text.trim().isEmpty
                        ? widget.profile.incomeSource
                        : _income.text.trim(),
                    monthlyBudget:
                        double.tryParse(_budget.text) ??
                        widget.profile.monthlyBudget,
                    graduationYear:
                        int.tryParse(_gradYear.text) ??
                        widget.profile.graduationYear,
                    financialGoal: _goal.text.trim().isEmpty
                        ? widget.profile.financialGoal
                        : _goal.text.trim(),
                  ),
                );
                Navigator.pop(context);
              },
              child: const Text('Save profile'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpenseSheet extends StatefulWidget {
  const _ExpenseSheet({
    required this.categories,
    required this.initialPeriod,
    required this.onSave,
  });

  final List<String> categories;
  final String initialPeriod;
  final ValueChanged<Expense> onSave;

  @override
  State<_ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends State<_ExpenseSheet> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  late String _category;
  late String _period;
  bool _flagged = false;

  @override
  void initState() {
    super.initState();
    _category = widget.categories.first;
    _period = widget.initialPeriod;
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _BottomSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PanelHeader(
            title: 'Quick add',
            subtitle: 'Log one student expense',
            icon: CupertinoIcons.plus_circle,
          ),
          const SizedBox(height: 18),
          _SegmentedTabs(
            value: _period,
            onChanged: (value) => setState(() => _period = value),
            options: const {'weekly': 'Weekly', 'monthly': 'Monthly'},
          ),
          const SizedBox(height: 16),
          _SheetField(controller: _title, label: 'Expense name'),
          _SheetField(
            controller: _amount,
            label: 'Amount',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          DropdownButtonFormField<String>(
            initialValue: _category,
            items: widget.categories.map((category) {
              return DropdownMenuItem(value: category, child: Text(category));
            }).toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() => _category = value);
              }
            },
            decoration: const InputDecoration(labelText: 'Category'),
          ),
          const SizedBox(height: 12),
          _SheetField(controller: _note, label: 'Note', maxLines: 2),
          SwitchListTile.adaptive(
            value: _flagged,
            onChanged: (value) => setState(() => _flagged = value),
            contentPadding: EdgeInsets.zero,
            title: const Text('Flag as unnecessary spending'),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                final amount = double.tryParse(_amount.text);
                if (amount == null || amount <= 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Enter a valid amount.')),
                  );
                  return;
                }
                final title = _title.text.trim().isEmpty
                    ? _category
                    : _title.text.trim();
                widget.onSave(
                  Expense(
                    id: 'exp_${DateTime.now().millisecondsSinceEpoch}',
                    title: title,
                    amount: amount,
                    category: _category,
                    period: _period,
                    date: DateTime.now(),
                    note: _note.text.trim(),
                    flagged: _flagged,
                  ),
                );
                Navigator.pop(context);
              },
              child: const Text('Add expense'),
            ),
          ),
        ],
      ),
    );
  }
}

class _BudgetLimitsSheet extends StatefulWidget {
  const _BudgetLimitsSheet({required this.categories, required this.onSave});

  final List<BudgetCategory> categories;
  final ValueChanged<List<BudgetCategory>> onSave;

  @override
  State<_BudgetLimitsSheet> createState() => _BudgetLimitsSheetState();
}

class _BudgetLimitsSheetState extends State<_BudgetLimitsSheet> {
  late final List<TextEditingController> _limitControllers;

  @override
  void initState() {
    super.initState();
    _limitControllers = widget.categories.map((category) {
      return TextEditingController(text: category.allocated.toStringAsFixed(0));
    }).toList();
  }

  @override
  void dispose() {
    for (final controller in _limitControllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _BottomSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PanelHeader(
            title: 'Category limits',
            subtitle: 'Set spending caps for each budget category',
            icon: CupertinoIcons.slider_horizontal_3,
          ),
          const SizedBox(height: 18),
          ...widget.categories.indexed.map((entry) {
            final index = entry.$1;
            final category = entry.$2;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: category.color,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      category.name,
                      style: Theme.of(
                        context,
                      ).textTheme.titleMedium?.copyWith(fontSize: 15),
                    ),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 132,
                    child: TextField(
                      controller: _limitControllers[index],
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(labelText: 'Limit'),
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                final updated = <BudgetCategory>[];
                for (var index = 0; index < widget.categories.length; index++) {
                  final amount = double.tryParse(
                    _limitControllers[index].text.trim(),
                  );
                  if (amount == null || amount < 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Enter valid category limits.'),
                      ),
                    );
                    return;
                  }
                  updated.add(
                    widget.categories[index].copyWith(allocated: amount),
                  );
                }

                widget.onSave(updated);
                Navigator.pop(context);
              },
              child: const Text('Save limits'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ForecastSheet extends StatefulWidget {
  const _ForecastSheet({required this.onSave});

  final ValueChanged<ForecastItem> onSave;

  @override
  State<_ForecastSheet> createState() => _ForecastSheetState();
}

class _ForecastSheetState extends State<_ForecastSheet> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  late final TextEditingController _dueDate;
  String _status = 'Upcoming';

  @override
  void initState() {
    super.initState();
    _dueDate = TextEditingController(
      text: inputDate(DateTime.now().add(const Duration(days: 7))),
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    _dueDate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _BottomSheetFrame(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PanelHeader(
            title: 'Upcoming cost',
            subtitle: 'Add a planned bill, fee, trip, or deadline',
            icon: CupertinoIcons.calendar_badge_plus,
          ),
          const SizedBox(height: 18),
          _SheetField(controller: _title, label: 'Cost name'),
          _SheetField(
            controller: _amount,
            label: 'Amount',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: TextField(
              controller: _dueDate,
              keyboardType: TextInputType.datetime,
              decoration: InputDecoration(
                labelText: 'Due date',
                suffixIcon: IconButton(
                  onPressed: _pickDate,
                  icon: const Icon(CupertinoIcons.calendar),
                  tooltip: 'Pick due date',
                ),
              ),
            ),
          ),
          DropdownButtonFormField<String>(
            initialValue: _status,
            items: const ['Upcoming', 'Planned', 'Recurring'].map((status) {
              return DropdownMenuItem(value: status, child: Text(status));
            }).toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() => _status = value);
              }
            },
            decoration: const InputDecoration(labelText: 'Status'),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () {
                final amount = double.tryParse(_amount.text.trim());
                final dueDate = DateTime.tryParse(_dueDate.text.trim());
                if (amount == null || amount <= 0 || dueDate == null) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Enter a valid cost.')),
                  );
                  return;
                }

                widget.onSave(
                  ForecastItem(
                    title: _title.text.trim().isEmpty
                        ? 'Upcoming cost'
                        : _title.text.trim(),
                    dueDate: DateTime(dueDate.year, dueDate.month, dueDate.day),
                    amount: amount,
                    status: _status,
                  ),
                );
                Navigator.pop(context);
              },
              child: const Text('Add cost'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _pickDate() async {
    final initialDate = DateTime.tryParse(_dueDate.text) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 3650)),
    );

    if (picked != null) {
      _dueDate.text = inputDate(picked);
    }
  }
}

class _BottomSheetFrame extends StatelessWidget {
  const _BottomSheetFrame({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomPadding),
      child: Container(
        constraints: const BoxConstraints(maxHeight: 720),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

class _SheetField extends StatelessWidget {
  const _SheetField({
    required this.controller,
    required this.label,
    this.keyboardType,
    this.maxLines = 1,
  });

  final TextEditingController controller;
  final String label;
  final TextInputType? keyboardType;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        maxLines: maxLines,
        decoration: InputDecoration(labelText: label),
      ),
    );
  }
}

class _SegmentedTabs extends StatelessWidget {
  const _SegmentedTabs({
    required this.value,
    required this.onChanged,
    required this.options,
  });

  final String value;
  final ValueChanged<String> onChanged;
  final Map<String, String> options;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF3F8),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: options.entries.map((entry) {
          final selected = entry.key == value;
          return Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              decoration: BoxDecoration(
                color: selected ? Colors.white : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                boxShadow: selected
                    ? [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.07),
                          blurRadius: 12,
                          offset: const Offset(0, 6),
                        ),
                      ]
                    : null,
              ),
              child: InkWell(
                onTap: () => onChanged(entry.key),
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    entry.value,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: selected
                          ? const Color(0xFF0F172A)
                          : const Color(0xFF64748B),
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _PanelHeader extends StatelessWidget {
  const _PanelHeader({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(icon, color: const Color(0xFF0F172A), size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 2),
              Text(subtitle, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ),
        ),
      ],
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F172A).withValues(alpha: 0.07),
            blurRadius: 26,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _SoftPill extends StatelessWidget {
  const _SoftPill({
    required this.text,
    required this.color,
    required this.foreground,
    this.subtle = false,
  });

  final String text;
  final Color color;
  final Color foreground;
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: subtle ? color.withValues(alpha: 0.15) : color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: foreground,
          fontSize: 12,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 178,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: const Color(0xFF10B981), size: 20),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 24,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFFCBD5E1),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class MetricData {
  const MetricData({
    required this.icon,
    required this.label,
    required this.value,
    required this.helper,
    required this.accent,
  });

  final IconData icon;
  final String label;
  final String value;
  final String helper;
  final Color accent;
}

class ZenithData {
  const ZenithData({
    required this.profile,
    required this.expenses,
    required this.categories,
    required this.forecast,
    required this.scholarships,
    required this.mentorPrompts,
  });

  final StudentProfile profile;
  final List<Expense> expenses;
  final List<BudgetCategory> categories;
  final List<ForecastItem> forecast;
  final List<Scholarship> scholarships;
  final List<MentorPrompt> mentorPrompts;

  factory ZenithData.fromJson(Map<String, dynamic> json) {
    return ZenithData(
      profile: StudentProfile.fromJson(json['profile'] as Map<String, dynamic>),
      expenses: (json['expenses'] as List<dynamic>)
          .map((item) => Expense.fromJson(item as Map<String, dynamic>))
          .toList(),
      categories: (json['budgetCategories'] as List<dynamic>)
          .map((item) => BudgetCategory.fromJson(item as Map<String, dynamic>))
          .toList(),
      forecast: (json['forecast'] as List<dynamic>)
          .map((item) => ForecastItem.fromJson(item as Map<String, dynamic>))
          .toList(),
      scholarships: (json['scholarships'] as List<dynamic>)
          .map((item) => Scholarship.fromJson(item as Map<String, dynamic>))
          .toList(),
      mentorPrompts: (json['mentorPrompts'] as List<dynamic>)
          .map((item) => MentorPrompt.fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'profile': profile.toJson(),
      'expenses': expenses.map((expense) => expense.toJson()).toList(),
      'budgetCategories': categories
          .map((category) => category.toJson())
          .toList(),
      'forecast': forecast.map((item) => item.toJson()).toList(),
      'scholarships': scholarships
          .map((scholarship) => scholarship.toJson())
          .toList(),
      'mentorPrompts': mentorPrompts.map((prompt) => prompt.toJson()).toList(),
    };
  }
}

class StudentProfile {
  const StudentProfile({
    required this.fullName,
    required this.graduationYear,
    required this.university,
    required this.major,
    required this.incomeSource,
    required this.monthlyBudget,
    required this.financialGoal,
    required this.savingsGoal,
    required this.savedAmount,
    required this.gpa,
  });

  final String fullName;
  final int graduationYear;
  final String university;
  final String major;
  final String incomeSource;
  final double monthlyBudget;
  final String financialGoal;
  final double savingsGoal;
  final double savedAmount;
  final double gpa;

  String get firstName => fullName.split(' ').first;

  double get savingsProgress {
    if (savingsGoal <= 0) {
      return 0;
    }
    return (savedAmount / savingsGoal).clamp(0.0, 1.0).toDouble();
  }

  factory StudentProfile.fromJson(Map<String, dynamic> json) {
    return StudentProfile(
      fullName: json['fullName'] as String,
      graduationYear: json['graduationYear'] as int,
      university: json['university'] as String,
      major: json['major'] as String,
      incomeSource: json['incomeSource'] as String,
      monthlyBudget: (json['monthlyBudget'] as num).toDouble(),
      financialGoal: json['financialGoal'] as String,
      savingsGoal: (json['savingsGoal'] as num).toDouble(),
      savedAmount: (json['savedAmount'] as num).toDouble(),
      gpa: (json['gpa'] as num).toDouble(),
    );
  }

  StudentProfile copyWith({
    String? fullName,
    int? graduationYear,
    String? university,
    String? major,
    String? incomeSource,
    double? monthlyBudget,
    String? financialGoal,
    double? savingsGoal,
    double? savedAmount,
    double? gpa,
  }) {
    return StudentProfile(
      fullName: fullName ?? this.fullName,
      graduationYear: graduationYear ?? this.graduationYear,
      university: university ?? this.university,
      major: major ?? this.major,
      incomeSource: incomeSource ?? this.incomeSource,
      monthlyBudget: monthlyBudget ?? this.monthlyBudget,
      financialGoal: financialGoal ?? this.financialGoal,
      savingsGoal: savingsGoal ?? this.savingsGoal,
      savedAmount: savedAmount ?? this.savedAmount,
      gpa: gpa ?? this.gpa,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'fullName': fullName,
      'graduationYear': graduationYear,
      'university': university,
      'major': major,
      'incomeSource': incomeSource,
      'monthlyBudget': monthlyBudget,
      'financialGoal': financialGoal,
      'savingsGoal': savingsGoal,
      'savedAmount': savedAmount,
      'gpa': gpa,
    };
  }
}

class Expense {
  const Expense({
    required this.id,
    required this.title,
    required this.amount,
    required this.category,
    required this.period,
    required this.date,
    required this.note,
    required this.flagged,
  });

  final String id;
  final String title;
  final double amount;
  final String category;
  final String period;
  final DateTime date;
  final String note;
  final bool flagged;

  factory Expense.fromJson(Map<String, dynamic> json) {
    return Expense(
      id: json['id'] as String,
      title: json['title'] as String,
      amount: (json['amount'] as num).toDouble(),
      category: json['category'] as String,
      period: json['period'] as String,
      date: DateTime.parse(json['date'] as String),
      note: json['note'] as String,
      flagged: json['flagged'] as bool,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'amount': amount,
      'category': category,
      'period': period,
      'date': date.toIso8601String(),
      'note': note,
      'flagged': flagged,
    };
  }
}

class BudgetCategory {
  const BudgetCategory({
    required this.name,
    required this.allocated,
    required this.spent,
    required this.color,
  });

  final String name;
  final double allocated;
  final double spent;
  final Color color;

  factory BudgetCategory.fromJson(Map<String, dynamic> json) {
    return BudgetCategory(
      name: json['name'] as String,
      allocated: (json['allocated'] as num).toDouble(),
      spent: (json['spent'] as num).toDouble(),
      color: hexColor(json['color'] as String),
    );
  }

  BudgetCategory copyWith({double? allocated, double? spent, Color? color}) {
    return BudgetCategory(
      name: name,
      allocated: allocated ?? this.allocated,
      spent: spent ?? this.spent,
      color: color ?? this.color,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'allocated': allocated,
      'spent': spent,
      'color': colorHex(color),
    };
  }
}

class ForecastItem {
  const ForecastItem({
    required this.title,
    required this.dueDate,
    required this.amount,
    required this.status,
  });

  final String title;
  final DateTime dueDate;
  final double amount;
  final String status;

  factory ForecastItem.fromJson(Map<String, dynamic> json) {
    return ForecastItem(
      title: json['title'] as String,
      dueDate: DateTime.parse(json['dueDate'] as String),
      amount: (json['amount'] as num).toDouble(),
      status: json['status'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'title': title,
      'dueDate': inputDate(dueDate),
      'amount': amount,
      'status': status,
    };
  }
}

class Scholarship {
  const Scholarship({
    required this.name,
    required this.provider,
    required this.matchScore,
    required this.amount,
    required this.deadline,
    required this.tip,
  });

  final String name;
  final String provider;
  final int matchScore;
  final double amount;
  final DateTime deadline;
  final String tip;

  factory Scholarship.fromJson(Map<String, dynamic> json) {
    return Scholarship(
      name: json['name'] as String,
      provider: json['provider'] as String,
      matchScore: json['matchScore'] as int,
      amount: (json['amount'] as num).toDouble(),
      deadline: DateTime.parse(json['deadline'] as String),
      tip: json['tip'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'provider': provider,
      'matchScore': matchScore,
      'amount': amount,
      'deadline': inputDate(deadline),
      'tip': tip,
    };
  }
}

class MentorPrompt {
  const MentorPrompt({required this.question, required this.answer});

  final String question;
  final String answer;

  factory MentorPrompt.fromJson(Map<String, dynamic> json) {
    return MentorPrompt(
      question: json['question'] as String,
      answer: json['answer'] as String,
    );
  }

  Map<String, dynamic> toJson() {
    return {'question': question, 'answer': answer};
  }
}

Color hexColor(String value) {
  final hex = value.replaceFirst('#', '');
  return Color(int.parse('FF$hex', radix: 16));
}

String colorHex(Color color) {
  final value = color.toARGB32() & 0xFFFFFF;
  return '#${value.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

String _prettyJson(Object value) {
  return const JsonEncoder.withIndent('  ').convert(value);
}

String dollars(double value) {
  final rounded = value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(2);
  return '\$$rounded';
}

String shortDate(DateTime date) {
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${months[date.month - 1]} ${date.day}';
}

String inputDate(DateTime date) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return '${date.year}-$month-$day';
}
