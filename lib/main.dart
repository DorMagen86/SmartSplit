// Flutter single-file MVP: Split Payments with unequal share support and default equal split
// Save as lib/main.dart in a new Flutter project. Requires dependency in pubspec.yaml:
//   shared_preferences: ^2.0.15

import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  runApp(SplitPaymentsApp());
}

class SplitPaymentsApp extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SmartSplit',
      theme: ThemeData(
        primarySwatch: Colors.teal,
      ),
      home: GroupsPage(),
    );
  }
}

class Group {
  String id;
  String name;
  List<Participant> participants;
  List<Expense> expenses;

  Group({required this.id, required this.name, List<Participant>? participants, List<Expense>? expenses})
      : participants = participants ?? [],
        expenses = expenses ?? [];

  factory Group.fromJson(Map<String, dynamic> j) => Group(
        id: j['id'],
        name: j['name'],
        participants: (j['participants'] as List).map((e) => Participant.fromJson(e)).toList(),
        expenses: (j['expenses'] as List).map((e) => Expense.fromJson(e)).toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'participants': participants.map((p) => p.toJson()).toList(),
        'expenses': expenses.map((e) => e.toJson()).toList(),
      };
}

class Participant {
  String id;
  String name;

  Participant({required this.id, required this.name});

  factory Participant.fromJson(Map<String, dynamic> j) => Participant(id: j['id'], name: j['name']);
  Map<String, dynamic> toJson() => {'id': id, 'name': name};
}

class Expense {
  String id;
  String description;
  double amount;
  String payerId;
  Map<String, double> shares; // participantId -> custom share amount
  String dateIso;

  Expense({required this.id, required this.description, required this.amount, required this.payerId, required this.shares, required this.dateIso});

  factory Expense.fromJson(Map<String, dynamic> j) => Expense(
        id: j['id'],
        description: j['description'],
        amount: (j['amount'] as num).toDouble(),
        payerId: j['payerId'],
        shares: Map<String, double>.from(j['shares']),
        dateIso: j['dateIso'],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'description': description,
        'amount': amount,
        'payerId': payerId,
        'shares': shares,
        'dateIso': dateIso,
      };
}

class Storage {
  static const String key = 'split_groups_v1';

  Future<List<Group>> loadGroups() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString(key);
    if (raw == null) return [];
    final arr = jsonDecode(raw) as List;
    return arr.map((e) => Group.fromJson(e)).toList();
  }

  Future<void> saveGroups(List<Group> groups) async {
    final sp = await SharedPreferences.getInstance();
    final raw = jsonEncode(groups.map((g) => g.toJson()).toList());
    await sp.setString(key, raw);
  }
}

class GroupsPage extends StatefulWidget {
  @override
  _GroupsPageState createState() => _GroupsPageState();
}

class _GroupsPageState extends State<GroupsPage> {
  final Storage storage = Storage();
  List<Group> groups = [];
  bool loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final g = await storage.loadGroups();
    setState(() {
      groups = g;
      loading = false;
    });
  }

  Future<void> _save() async {
    await storage.saveGroups(groups);
  }

  void _createGroup() async {
    final nameController = TextEditingController();
    final res = await showDialog<String?>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Create group'),
        content: TextField(
          controller: nameController,
          decoration: InputDecoration(labelText: 'Name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(context, nameController.text.trim()),
              child: Text('Create')),
        ],
      ),
    );

    if (res != null && res.isNotEmpty) {
      final g = Group(id: DateTime.now().millisecondsSinceEpoch.toString(), name: res);
      setState(() => groups.add(g));
      await _save();
    }
  }

  void _openGroup(Group g) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => GroupPage(group: g, onChanged: (updated) async {
      final idx = groups.indexWhere((x) => x.id == updated.id);
      if (idx >= 0) {
        setState(() => groups[idx] = updated);
        await _save();
      }
    })));
    await _load();
  }

  void _deleteGroup(Group g) async {
    final ok = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
      title: Text('Delete group?'),
      content: Text('Delete group "${g.name}" and all its data?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context,false), child: Text('Cancel')),
        ElevatedButton(onPressed: () => Navigator.pop(context,true), child: Text('Delete')),
      ],
    ));
    if (ok == true) {
      setState(() => groups.removeWhere((x) => x.id == g.id));
      await _save();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Groups')),
      body: loading
          ? Center(child: CircularProgressIndicator())
          : groups.isEmpty
              ? Center(child: Text('No groups yet. Tap + to create.'))
              : ListView.builder(
                  itemCount: groups.length,
                  itemBuilder: (_, i) {
                    final g = groups[i];
                    return ListTile(
                      title: Text(g.name),
                      subtitle: Text('${g.participants.length} people · ${g.expenses.length} expenses'),
                      onTap: () => _openGroup(g),
                      trailing: IconButton(icon: Icon(Icons.delete), onPressed: () => _deleteGroup(g)),
                    );
                  },
                ),
      floatingActionButton: FloatingActionButton(
        onPressed: _createGroup,
        child: Icon(Icons.add),
      ),
    );
  }
}

class GroupPage extends StatefulWidget {
  final Group group;
  final ValueChanged<Group> onChanged;
  GroupPage({required this.group, required this.onChanged});

  @override
  _GroupPageState createState() => _GroupPageState();
}

class _GroupPageState extends State<GroupPage> {
  late Group g;

  @override
  void initState() {
    super.initState();
    g = Group.fromJson(widget.group.toJson());
  }

  Future<void> _addParticipant() async {
    final controller = TextEditingController();
    final name = await showDialog<String?>(context: context, builder: (_) => AlertDialog(
      title: Text('Add participant'),
      content: TextField(controller: controller, decoration: InputDecoration(labelText: 'Name')),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel')), ElevatedButton(onPressed: () => Navigator.pop(context, controller.text.trim()), child: Text('Add'))],
    ));

    if (name != null && name.isNotEmpty) {
      setState(() => g.participants.add(Participant(id: DateTime.now().millisecondsSinceEpoch.toString(), name: name)));
      widget.onChanged(g);
    }
  }

  Future<void> _addExpense() async {
    if (g.participants.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Add at least one participant first')));
      return;
    }

    final descCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    String payerId = g.participants.first.id;
    final shares = {for (var p in g.participants) p.id: 0.0};

    // פונקציה לאתחול חלוקה שווה
    void setEqualShares() {
      final totalAmount = double.tryParse(amountCtrl.text.replaceAll(',', '.')) ?? 0.0;
      final count = g.participants.length;
      final defaultShare = count > 0 ? totalAmount / count : 0.0;
      for (var p in g.participants) {
        shares[p.id] = defaultShare;
      }
    }

    // אתחל עם חלוקה שווה (סכום 0 עדיין)
    setEqualShares();

    final res = await showDialog<bool?>(context: context, builder: (_) {
      return StatefulBuilder(builder: (context, setStateDialog) {
        return AlertDialog(
          title: Text('Add expense'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: descCtrl, decoration: InputDecoration(labelText: 'Description')),
                TextField(
                  controller: amountCtrl,
                  decoration: InputDecoration(labelText: 'Total Amount'),
                  keyboardType: TextInputType.numberWithOptions(decimal: true),
                  onChanged: (val) {
                    setStateDialog(() {
                      setEqualShares();
                    });
                  },
                ),
                DropdownButtonFormField<String>(
                  value: payerId,
                  items: g.participants
                      .map((p) => DropdownMenuItem(child: Text(p.name), value: p.id))
                      .toList(),
                  onChanged: (v) => setStateDialog(() => payerId = v!),
                ),
                SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Enter each participant share:', style: TextStyle(fontWeight: FontWeight.bold)),
                    TextButton(
                      onPressed: () {
                        setStateDialog(() {
                          setEqualShares();
                        });
                      },
                      child: Text('Equal split'),
                    ),
                  ],
                ),
                ...g.participants.map((p) => TextField(
                      decoration: InputDecoration(labelText: p.name),
                      keyboardType: TextInputType.numberWithOptions(decimal: true),
                      controller: TextEditingController(
                          text: shares[p.id]?.toStringAsFixed(2) ?? '0.00'),
                      onChanged: (val) {
                        shares[p.id] = double.tryParse(val.replaceAll(',', '.')) ?? 0.0;
                      },
                    )),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text('Cancel')),
            ElevatedButton(onPressed: () => Navigator.pop(context, true), child: Text('Add')),
          ],
        );
      });
    });

    if (res == true) {
      final totalAmount = double.tryParse(amountCtrl.text.replaceAll(',', '.')) ?? 0.0;
      final sumShares = shares.values.fold(0.0, (a, b) => a + b);
      if (totalAmount <= 0 || sumShares <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Invalid total or shares')));
        return;
      }
      setState(() => g.expenses.add(Expense(
            id: DateTime.now().millisecondsSinceEpoch.toString(),
            description: descCtrl.text.trim(),
            amount: totalAmount,
            payerId: payerId,
            shares: shares,
            dateIso: DateTime.now().toIso8601String(),
          )));
      widget.onChanged(g);
    }
  }

  Map<String, double> _computeBalances() {
    final balances = {for (var p in g.participants) p.id: 0.0};
    for (var e in g.expenses) {
      e.shares.forEach((pid, share) {
        balances[pid] = (balances[pid] ?? 0) - share;
      });
      balances[e.payerId] = (balances[e.payerId] ?? 0) + e.amount;
    }
    return balances;
  }

  List<Map<String, dynamic>> _settle() {
    final balances = _computeBalances();
    final creditors = <Map<String, dynamic>>[];
    final debtors = <Map<String, dynamic>>[];
    balances.forEach((id, val) {
      final rounded = double.parse(val.toStringAsFixed(2));
      if (rounded > 0.001) creditors.add({'id': id, 'amount': rounded});
      else if (rounded < -0.001) debtors.add({'id': id, 'amount': -rounded});
    });

    creditors.sort((a, b) => b['amount'].compareTo(a['amount']));
    debtors.sort((a, b) => b['amount'].compareTo(a['amount']));

    final transfers = <Map<String, dynamic>>[];
    int i = 0, j = 0;
    while (i < debtors.length && j < creditors.length) {
      final owe = debtors[i]['amount'] as double;
      final recv = creditors[j]['amount'] as double;
      final take = owe < recv ? owe : recv;
      transfers.add({'from': debtors[i]['id'], 'to': creditors[j]['id'], 'amount': double.parse(take.toStringAsFixed(2))});
      debtors[i]['amount'] = double.parse((owe - take).toStringAsFixed(2));
      creditors[j]['amount'] = double.parse((recv - take).toStringAsFixed(2));
      if ((debtors[i]['amount'] as double) <= 0.001) i++;
      if ((creditors[j]['amount'] as double) <= 0.001) j++;
    }
    return transfers;
  }

  String _nameOf(String id) {
    return g.participants.firstWhere((p) => p.id == id, orElse: () => Participant(id: id, name: '?')).name;
  }

  void _deleteParticipant(String id) {
    setState(() {
      g.participants.removeWhere((p) => p.id == id);
      for (var e in g.expenses) {
        e.shares.remove(id);
      }
    });
    widget.onChanged(g);
  }

  void _deleteExpense(String id) {
    setState(() {
      g.expenses.removeWhere((e) => e.id == id);
    });
    widget.onChanged(g);
  }

  @override
  Widget build(BuildContext context) {
    final balances = _computeBalances();
    final transfers = _settle();
    return Scaffold(
      appBar: AppBar(title: Text(g.name)),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(12.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Participants', style: Theme.of(context).textTheme.titleLarge),
              ...g.participants.map((p) => ListTile(
                    title: Text(p.name),
                    subtitle: Text('Balance: ${balances[p.id]!.toStringAsFixed(2)}'),
                    trailing: IconButton(icon: Icon(Icons.delete), onPressed: () => _deleteParticipant(p.id)),
                  )),
              ElevatedButton.icon(onPressed: _addParticipant, icon: Icon(Icons.person_add), label: Text('Add participant')),
              Divider(),
              Text('Expenses', style: Theme.of(context).textTheme.titleLarge),
              ...g.expenses.map((e) => ListTile(
                    title: Text(e.description.isEmpty ? 'Expense' : e.description),
                    subtitle: Text('Amount: ${e.amount.toStringAsFixed(2)} · Payer: ${_nameOf(e.payerId)}'),
                    trailing: IconButton(icon: Icon(Icons.delete), onPressed: () => _deleteExpense(e.id)),
                  )),
              ElevatedButton.icon(onPressed: _addExpense, icon: Icon(Icons.add), label: Text('Add expense')),
              Divider(),
              Text('Suggested transfers', style: Theme.of(context).textTheme.titleLarge),
              if (transfers.isEmpty) Text('All settled!') else ...transfers.map((t) => ListTile(title: Text('${_nameOf(t['from'])} → ${_nameOf(t['to'])}'), subtitle: Text('${(t['amount'] as double).toStringAsFixed(2)}'))),
              ElevatedButton.icon(onPressed: () { widget.onChanged(g); Navigator.pop(context); }, icon: Icon(Icons.check), label: Text('Save & Back')),
            ],
          ),
        ),
      ),
    );
  }
}
