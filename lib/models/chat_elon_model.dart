import '../utils/helpers.dart';
import 'elon_model.dart';

/// Chatda ko'rsatiladigan qisqa e'lon kartasi (xabar qaysi e'lon haqida).
class ChatElonModel {
  final int id;
  final int? userId;
  final String marka;
  final String? model;
  final int yil;
  final String narx;
  final String valyuta;
  final String? holati;
  final String? thumb;

  const ChatElonModel({
    required this.id,
    this.userId,
    required this.marka,
    this.model,
    required this.yil,
    required this.narx,
    required this.valyuta,
    this.holati,
    this.thumb,
  });

  factory ChatElonModel.fromJson(Map<String, dynamic> json) {
    return ChatElonModel(
      id: (json['id'] as num).toInt(),
      userId: (json['user_id'] as num?)?.toInt(),
      marka: json['marka'] as String? ?? '',
      model: json['model'] as String?,
      yil: (json['yil'] as num?)?.toInt() ?? 0,
      narx: json['narx']?.toString() ?? '0',
      valyuta: json['valyuta'] as String? ?? 'USD',
      holati: json['holati'] as String?,
      thumb: json['thumb'] as String?,
    );
  }

  factory ChatElonModel.fromElon(ElonModel e) {
    return ChatElonModel(
      id: e.id,
      userId: e.userId,
      marka: e.marka,
      model: e.model,
      yil: e.yil,
      narx: e.narx,
      valyuta: e.valyuta,
      holati: e.holati,
      thumb: e.images.isNotEmpty ? e.images.first.url : null,
    );
  }

  String get title => [marka, if (model != null && model!.isNotEmpty) model].join(' ');

  String get subtitle => '${yil > 0 ? '$yil · ' : ''}${formatPrice(narx, valyuta)}';

  String? get statusLabel => switch (holati) {
        'sold' => 'Sotilgan',
        'inactive' => 'Faol emas',
        _ => null,
      };
}
