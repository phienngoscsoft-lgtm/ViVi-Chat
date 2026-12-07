/// Feature Vị trí — snapshot toạ độ chia sẻ. Mirror shape của
/// `DmDtos.LocationRef` backend. `label` là tên ngắn ("Vị trí hiện tại" hoặc
/// tên địa điểm); `address` là địa chỉ đầy đủ (có thể null).
class LocationRef {
  final double latitude;
  final double longitude;
  final String? label;
  final String? address;

  const LocationRef({
    required this.latitude,
    required this.longitude,
    this.label,
    this.address,
  });

  factory LocationRef.fromJson(Map<String, dynamic> json) => LocationRef(
    latitude: (json['latitude'] as num).toDouble(),
    longitude: (json['longitude'] as num).toDouble(),
    label: json['label'] as String?,
    address: json['address'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    if (label != null) 'label': label,
    if (address != null) 'address': address,
  };
}
