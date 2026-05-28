import 'package:filemanager/services/sms_service.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

void main() => runApp(const MyApp());

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return const MaterialApp(home: SmsPage());
  }
}

class SmsPage extends StatefulWidget {
  const SmsPage({super.key});

  @override
  State<SmsPage> createState() => _SmsPageState();
}

class _SmsPageState extends State<SmsPage> {
  List<Map> sims = [];
  int? selectedSim;

  @override
  void initState() {
    super.initState();
    loadSims();
  }

  Future<void> loadSims() async {
    await Permission.phone.request(); // 🔥 CRITICAL

    sims = await SmsService.getSimCards();

    print("SIM COUNT: ${sims.length}");
    print("SIM DATA: $sims");

    // 🔥 AUTO-SELECT KUNG IISA LANG ANG SIM SLOT
    if (sims.length == 1) {
      selectedSim = sims[0]['subscriptionId'];
    }
    setState(() {});
  }

  Future<void> send() async {
    if (selectedSim == null) return;

    // 🔥 IMPORTANT: request SMS permission
    final status = await Permission.sms.request();

    if (!status.isGranted) {
      print("SMS permission denied");
      return;
    }

    final res = await SmsService.sendSms(
      subscriptionId: selectedSim!,
      number: "09053485480",
      message: "Hello Production SMS from Flutter App",
    );

    print(res);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Production SMS")),

      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [

            if (sims.isEmpty)
              const Text("No SIM card detected")
            else if (sims.length > 1) ...[
              const Text(
                "Select SIM",
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 10),
              RadioGroup<int>(
                groupValue: selectedSim,
                onChanged: (val) {
                  setState(() { selectedSim = val; });
                },
                child: Column(
                  children: sims.map((sim) {
                    return RadioListTile<int>(
                      title: Text(sim['displayName'] ?? 'SIM'),
                      subtitle: Text(sim['carrierName'] ?? ''),
                      value: sim['subscriptionId'],
                    );
                  }).toList(),
                ),
              ),
            ] else ...[
              // Kung iisa lang ang SIM, i-display na lang kung anong SIM ang gagamitin
              Text(
                "Using SIM: ${sims[0]['displayName']} (${sims[0]['carrierName']})",
                style: const TextStyle(fontSize: 16, fontStyle: FontStyle.italic),
              ),
            ],

            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: send,
                child: const Text("Send SMS"),
              ),
            ),
          ],
        ),
      ),
    );
  }
}