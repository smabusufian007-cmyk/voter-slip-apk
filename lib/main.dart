import 'dart:convert';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';

void main() {
  runApp(const VoterSlipApp());
}

class VoterSlipApp extends StatelessWidget {
  const VoterSlipApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Offline Voter Slip',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.green),
        useMaterial3: true,
      ),
      home: const VoterSlipHomePage(),
    );
  }
}

class VoterSlipHomePage extends StatefulWidget {
  const VoterSlipHomePage({super.key});

  @override
  State<VoterSlipHomePage> createState() => _VoterSlipHomePageState();
}

class _VoterSlipHomePageState extends State<VoterSlipHomePage> {
  final TextEditingController _candidateController = TextEditingController();
  final TextEditingController _symbolController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();

  List<BluetoothInfo> _devices = [];
  String? _selectedMac;
  bool _isConnected = false;

  List<List<String>> _voters = [];
  List<List<String>> _filteredVoters = [];
  String _status = 'অফলাইন মোড প্রস্তুত। CSV ফাইল লোড করুন।';

  @override
  void dispose() {
    _candidateController.dispose();
    _symbolController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCsvFile() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );
      if (result == null || result.files.single.path == null) return;

      final file = File(result.files.single.path!);
      final content = await file.readAsString(encoding: utf8);
      final rows = const CsvToListConverter(shouldParseNumbers: false).convert(content);

      final parsed = rows
          .map((row) => row.map((cell) => cell.toString().trim()).toList())
          .where((row) => row.any((cell) => cell.isNotEmpty))
          .toList();

      setState(() {
        _voters = parsed;
        _filteredVoters = parsed;
        _status = 'CSV লোড হয়েছে: ${parsed.length} টি সারি';
      });
    } catch (e) {
      setState(() {
        _status = 'CSV পড়তে সমস্যা হয়েছে: $e';
      });
    }
  }

  void _filterVoters(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      setState(() => _filteredVoters = _voters);
      return;
    }
    setState(() {
      _filteredVoters = _voters
          .where((row) => row.join(' ').toLowerCase().contains(q))
          .toList();
    });
  }

  Future<void> _scanBluetooth() async {
    try {
      final hasPerm = await PrintBluetoothThermal.permissionBluetooth;
      final isEnabled = await PrintBluetoothThermal.bluetoothEnabled;
      if (!hasPerm || !isEnabled) {
        setState(() => _status = 'Bluetooth চালু করুন ও অনুমতি দিন।');
        return;
      }

      final list = await PrintBluetoothThermal.pairedBluetooths;
      setState(() {
        _devices = list;
        _selectedMac = list.isNotEmpty ? list.first.macAdress : null;
        _status = list.isEmpty
            ? 'Paired প্রিন্টার পাওয়া যায়নি। Settings থেকে Pair করুন।'
            : '${list.length} টি প্রিন্টার পাওয়া গেছে।';
      });
    } catch (e) {
      setState(() => _status = 'Bluetooth স্ক্যান ব্যর্থ: $e');
    }
  }

  Future<void> _connectPrinter() async {
    if (_selectedMac == null) return;
    try {
      final ok = await PrintBluetoothThermal.connect(macPrinterAddress: _selectedMac!);
      setState(() {
        _isConnected = ok;
        _status = ok ? 'প্রিন্টার কানেক্ট হয়েছে।' : 'প্রিন্টারে কানেক্ট করা যায়নি।';
      });
    } catch (e) {
      setState(() => _status = 'কানেকশন এরর: $e');
    }
  }

  Future<void> _printSlip(List<String> row) async {
    try {
      final connected = await PrintBluetoothThermal.connectionStatus;
      if (!connected) {
        setState(() => _status = 'আগে Bluetooth প্রিন্টার কানেক্ট করুন।');
        return;
      }

      final candidate = _candidateController.text.trim();
      final symbol = _symbolController.text.trim();
      final details = row.join(' | ');

      final slip = StringBuffer()
        ..writeln('==============================')
        ..writeln('       VOTER SLIP')
        ..writeln('==============================')
        ..writeln('Candidate: $candidate')
        ..writeln('Symbol   : $symbol')
        ..writeln('------------------------------')
        ..writeln(details)
        ..writeln('==============================')
        ..writeln('\n\n');

      await PrintBluetoothThermal.writeBytes(utf8.encode(slip.toString()));
      setState(() => _status = 'স্লিপ প্রিন্ট কমান্ড পাঠানো হয়েছে।');
    } catch (e) {
      setState(() => _status = 'প্রিন্ট ব্যর্থ: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Offline Voter Slip Printer')),
      body: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            TextField(
              controller: _candidateController,
              decoration: const InputDecoration(
                labelText: 'প্রার্থীর নাম',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _symbolController,
              decoration: const InputDecoration(
                labelText: 'মার্কার নাম',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  onPressed: _loadCsvFile,
                  icon: const Icon(Icons.upload_file),
                  label: const Text('CSV লোড'),
                ),
                ElevatedButton.icon(
                  onPressed: _scanBluetooth,
                  icon: const Icon(Icons.bluetooth_searching),
                  label: const Text('প্রিন্টার খুঁজুন'),
                ),
                ElevatedButton.icon(
                  onPressed: _selectedMac == null ? null : _connectPrinter,
                  icon: const Icon(Icons.link),
                  label: Text(_isConnected ? 'কানেক্টেড' : 'কানেক্ট'),
                ),
              ],
            ),
            if (_devices.isNotEmpty) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: _selectedMac,
                items: _devices
                    .map(
                      (d) => DropdownMenuItem(
                        value: d.macAdress,
                        child: Text('${d.name} (${d.macAdress})'),
                      ),
                    )
                    .toList(),
                onChanged: (val) => setState(() => _selectedMac = val),
                decoration: const InputDecoration(
                  labelText: 'Bluetooth প্রিন্টার',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: 8),
            TextField(
              controller: _searchController,
              onChanged: _filterVoters,
              decoration: const InputDecoration(
                labelText: 'ভোটার খুঁজুন (নাম / ভোটার নং)',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(_status, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
            const SizedBox(height: 6),
            Expanded(
              child: _filteredVoters.isEmpty
                  ? const Center(child: Text('কোনো ভোটার ডেটা নেই'))
                  : ListView.builder(
                      itemCount: _filteredVoters.length,
                      itemBuilder: (context, index) {
                        final row = _filteredVoters[index];
                        return Card(
                          child: ListTile(
                            title: Text(row.join(' | ')),
                            trailing: IconButton(
                              icon: const Icon(Icons.print),
                              onPressed: () => _printSlip(row),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
