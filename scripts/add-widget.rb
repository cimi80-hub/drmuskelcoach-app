# Fügt das Homescreen-Widget (DrMuskelWidget) als eigenes Ziel hinzu und bettet es in die iPhone-App ein.
begin
  require 'xcodeproj'
rescue LoadError
  Gem.paths = { 'GEM_PATH' => "#{Gem.user_dir}:#{Gem.path.join(':')}" }
  require 'xcodeproj'
end
require 'fileutils'
SRC = 'scripts/widget'
DST = 'ios/App/DrMuskelWidget'
FileUtils.rm_rf(DST); FileUtils.cp_r(SRC, DST)
FileUtils.cp('plugins/watch-bridge/ios/Sources/WatchBridgePlugin/SharedStore.swift', DST)   # gemeinsamer Speicher, gleicher Code wie in der App
proj = Xcodeproj::Project.open('ios/App/App.xcodeproj')
app = proj.targets.find { |t| t.name == 'App' } or abort 'Target App fehlt'
if proj.targets.any? { |t| t.name == 'DrMuskelWidget' }
  puts 'Widget-Ziel existiert schon'; exit 0
end
w = proj.new_target(:app_extension, 'DrMuskelWidget', :ios, '17.0', nil, :swift)
grp = proj.main_group.new_group('DrMuskelWidget', 'DrMuskelWidget')
Dir.glob("#{DST}/*.swift").sort.each { |f| w.source_build_phase.add_file_reference(grp.new_reference(File.basename(f))) }
%w[Assets.xcassets PrivacyInfo.xcprivacy].each { |f| w.resources_build_phase.add_file_reference(grp.new_reference(f)) }
vg = grp.new_variant_group('Localizable.strings')
%w[de en].each { |l| r = vg.new_reference("#{l}.lproj/Localizable.strings"); r.name = l; r.last_known_file_type = 'text.plist.strings' }
w.resources_build_phase.add_file_reference(vg)
grp.new_reference('Info.plist')
grp.new_reference('DrMuskelWidget.entitlements')
w.build_configurations.each do |c|
  b = c.build_settings
  b['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.drmuskelcoach.app.widget'
  b['PRODUCT_NAME'] = 'DrMuskelWidget'
  b['INFOPLIST_FILE'] = 'DrMuskelWidget/Info.plist'
  b['GENERATE_INFOPLIST_FILE'] = 'NO'
  b['CODE_SIGN_ENTITLEMENTS'] = 'DrMuskelWidget/DrMuskelWidget.entitlements'
  b['CODE_SIGN_STYLE'] = 'Automatic'
  b['TARGETED_DEVICE_FAMILY'] = '1'
  b['IPHONEOS_DEPLOYMENT_TARGET'] = '17.0'
  b['SWIFT_VERSION'] = '5.0'
  b['APPLICATION_EXTENSION_API_ONLY'] = 'YES'
  b['SKIP_INSTALL'] = 'YES'
  b['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks', '@executable_path/../../Frameworks']
  b['MARKETING_VERSION'] = '1.0'
  b['CURRENT_PROJECT_VERSION'] = '1'
end
# In die iPhone-App einbetten
app.add_dependency(w)
phase = app.new_copy_files_build_phase('Embed Foundation Extensions')
phase.dst_subfolder_spec = '13'
bf = phase.add_file_reference(w.product_reference, true)
bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
proj.save
puts 'Widget eingebunden'
