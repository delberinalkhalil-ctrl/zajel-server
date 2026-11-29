import 'dart:convert';

import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;

import 'models.dart';
import 'plat.dart';

class Place {
  Place(this.loc, this.city, this.country);
  final LatLon loc;
  final String city;
  final String country; // ISO alpha-2, may be empty
}

/// Approximate location (city level). Returns null if the user declines; they can then pick a country by hand.
Future<Place?> currentPlace(String lang) async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) return null;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
    final pos = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.low, timeLimit: Duration(seconds: 20)),
    );
    var city = '', cc = '';
    if (isWebApp) {
      // No geocoder in the browser: a free client-side lookup gives the city and country.
      try {
        final u = Uri.https('api.bigdatacloud.net', '/data/reverse-geocode-client',
            {'latitude': '${pos.latitude}', 'longitude': '${pos.longitude}', 'localityLanguage': lang});
        final j = jsonDecode(utf8.decode((await http.get(u).timeout(const Duration(seconds: 10))).bodyBytes)) as Map<String, dynamic>;
        city = ['${j['city'] ?? ''}', '${j['locality'] ?? ''}', '${j['principalSubdivision'] ?? ''}'].firstWhere((e) => e.isNotEmpty, orElse: () => '');
        cc = '${j['countryCode'] ?? ''}'.toUpperCase();
      } catch (_) {}
      return Place(LatLon(pos.latitude, pos.longitude), city, cc);
    }
    try {
      await setLocaleIdentifier(lang);
      final pm = await placemarkFromCoordinates(pos.latitude, pos.longitude);
      if (pm.isNotEmpty) {
        final p = pm.first;
        city = [p.locality, p.subAdministrativeArea, p.administrativeArea]
            .firstWhere((e) => e != null && e.isNotEmpty, orElse: () => '')!;
        cc = (p.isoCountryCode ?? '').toUpperCase();
      }
    } catch (_) {}
    return Place(LatLon(pos.latitude, pos.longitude), city, cc);
  } catch (_) {
    return null;
  }
}
