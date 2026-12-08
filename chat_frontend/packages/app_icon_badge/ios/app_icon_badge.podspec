Pod::Spec.new do |s|
  s.name             = 'app_icon_badge'
  s.version          = '0.0.1'
  s.summary          = 'Đặt số tin chưa đọc lên icon app.'
  s.description      = 'Plugin cục bộ của ViVi Chat: đặt số tin chưa đọc lên icon app trên iOS.'
  s.homepage         = 'https://github.com/phienngoscsoft-lgtm/app-chat'
  s.license          = { :type => 'Proprietary' }
  s.author           = 'ViVi Chat'
  s.source           = { :path => '.' }
  s.source_files     = 'Classes/**/*'
  s.dependency 'Flutter'
  s.platform         = :ios, '15.0'
  s.swift_version    = '5.0'

  # Flutter.framework không có slice i386.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
end
