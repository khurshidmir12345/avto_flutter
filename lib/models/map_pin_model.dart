import '../utils/helpers.dart';

/// Xaritadagi bitta e'lon nuqtasi (GET /elonlar/map).
class MapPinModel {
  final int id;
  final double lat;
  final double lng;
  /// true — joy shahar nomidan taxminan olingan (eski e'lon)
  final bool approx;
  final String marka;
  final String? model;
  final int yil;
  final int probeg;
  final String narx;
  final String valyuta;
  final String? rang;
  final String? shahar;
  final String? thumb;

  const MapPinModel({
    required this.id,
    required this.lat,
    required this.lng,
    required this.approx,
    required this.marka,
    this.model,
    required this.yil,
    required this.probeg,
    required this.narx,
    required this.valyuta,
    this.rang,
    this.shahar,
    this.thumb,
  });

  factory MapPinModel.fromJson(Map<String, dynamic> json) {
    return MapPinModel(
      id: (json['id'] as num).toInt(),
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      approx: json['approx'] == true,
      marka: json['marka'] as String? ?? '',
      model: json['model'] as String?,
      yil: (json['yil'] as num?)?.toInt() ?? 0,
      probeg: (json['probeg'] as num?)?.toInt() ?? 0,
      narx: json['narx']?.toString() ?? '0',
      valyuta: json['valyuta'] as String? ?? 'USD',
      rang: json['rang'] as String?,
      shahar: json['shahar'] as String?,
      thumb: json['thumb'] as String?,
    );
  }

  String get title => [marka, if (model != null && model!.isNotEmpty) model].join(' ');
  String get priceShort => formatPrice(narx, valyuta, compact: true);
  String get priceFull => formatPrice(narx, valyuta);
}
