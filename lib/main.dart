import 'dart:async';
import 'package:flutter/material.dart';
import 'package:sensors_plus/sensors_plus.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'db_helper.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Barometer Wear',
      theme: ThemeData(
        primarySwatch: Colors.blue,
        visualDensity: VisualDensity.compact,
        useMaterial3: true,
        brightness: Brightness.dark, // Wear OS apps are usually dark
      ),
      home: const WatchScreen(),
    );
  }
}

class WatchScreen extends StatefulWidget {
  const WatchScreen({super.key});

  @override
  State<WatchScreen> createState() => _WatchScreenState();
}

class _WatchScreenState extends State<WatchScreen> {
  double _currentPressure = 0.0;
  List<Map<String, dynamic>> _history = [];
  StreamSubscription<BarometerEvent>? _subscription;
  Timer? _saveTimer;
  String _weatherPrediction = "Analyzing...";

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _startListening();
    // Save reading every minute while app is open
    _saveTimer = Timer.periodic(const Duration(minutes: 1), (timer) {
      _saveReading();
    });
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _saveTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    final history = await DBHelper.instance.getRecentReadings(limit: 100);
    setState(() {
      _history = history;
      if (_history.isNotEmpty) {
        _updatePrediction();
      }
    });
  }

  Future<void> _saveReading() async {
    if (_currentPressure == 0.0) return;
    await DBHelper.instance.insertReading(_currentPressure, DateTime.now());
    await DBHelper.instance.cleanupOldReadings();
    _loadHistory(); // Reload to update graph
  }

  void _startListening() {
    _subscription = barometerEventStream().listen((BarometerEvent event) {
      if (mounted) {
        setState(() {
          _currentPressure = event.pressure;
          // If it's the first reading, save it immediately so we have something
          if (_history.isEmpty) {
             _saveReading();
          }
        });
      }
    }, onError: (error) {
      // Handle error, maybe no sensor available
      setState(() {
        _weatherPrediction = "No Sensor";
      });
    });
  }

  void _updatePrediction() {
    if (_history.length < 2) {
      _weatherPrediction = "Collecting data...";
      return;
    }

    // Simple prediction based on 3-hour trend (or max available)
    // Get oldest reading within last 3 hours
    final now = DateTime.now().millisecondsSinceEpoch;
    final threeHoursAgo = now - (3 * 60 * 60 * 1000);
    
    Map<String, dynamic>? comparisonReading;
    // History is ordered by timestamp DESC (newest first)
    for (var reading in _history.reversed) {
       if (reading['timestamp'] >= threeHoursAgo) {
         comparisonReading = reading;
         break; // Found the oldest valid reading in the window
       }
    }

    if (comparisonReading == null) {
       _weatherPrediction = "Need more data";
       return;
    }

    double oldPressure = comparisonReading['pressure'];
    double diff = _currentPressure - oldPressure;
    
    // Basic algorithm:
    // Rising > 1 hPa: Fair/Good
    // Falling > 1 hPa: Storm/Rain
    // Stable (+- 1): Stable
    
    if (diff > 1.0) {
      _weatherPrediction = "Clearing ☀";
    } else if (diff < -1.0) {
      _weatherPrediction = "Storm likely 🌧";
    } else {
      _weatherPrediction = "Stable ☁";
    }
  }

  @override
  Widget build(BuildContext context) {
    // Optimized for round screen: Center everything and use padding
    return Scaffold(
      body: Center(
        child: Container(
          color: Colors.black,
          width: double.infinity,
          height: double.infinity,
          // Round screen padding assumption
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const SizedBox(height: 10),
              Text(
                "${_currentPressure.toStringAsFixed(1)} hPa",
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white),
              ),
              const SizedBox(height: 4),
              Text(
                _weatherPrediction,
                style: const TextStyle(fontSize: 14, color: Colors.blueAccent),
                textAlign: TextAlign.center,
              ),
              Expanded(
                child: _history.isEmpty
                    ? const Center(child: Text("Waiting for data...", style: TextStyle(color: Colors.grey)))
                    : Padding(
                        padding: const EdgeInsets.only(top: 10.0, bottom: 10.0),
                        child: LineChart(
                          LineChartData(
                            gridData: const FlGridData(show: false),
                            titlesData: const FlTitlesData(show: false),
                            borderData: FlBorderData(show: false),
                            lineTouchData: const LineTouchData(enabled: false), // Disable touch on watch
                            lineBarsData: [
                              LineChartBarData(
                                spots: _history.map((e) {
                                  return FlSpot(
                                    e['timestamp'].toDouble(),
                                    e['pressure'],
                                  );
                                }).toList(),
                                isCurved: true,
                                color: Colors.blue,
                                barWidth: 3,
                                dotData: const FlDotData(show: false),
                                belowBarData: BarAreaData(show: true, color: Colors.blue.withOpacity(0.3)),
                              ),
                            ],
                          ),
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