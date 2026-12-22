# Fügt die Apple-Watch-App (DrMuskelWatch) als eigenes Ziel hinzu und bettet sie in die iPhone-App ein.
begin
  require 'xcodeproj'
rescue LoadError
  Gem.paths = { 'GEM_PATH' => "#{Gem.user_dir}:#{Gem.path.join(':')}" }
  require 'xcodeproj'
end
require 'fileutils'
SRC = 'scripts/watch/DrMuskelWatch'
DST = 'ios/App/DrMuskelWatch'
FileUtils.rm_rf(DST); FileUtils.cp_r(SRC, DST)
proj = Xcodeproj::Project.open('ios/App/App.xcodeproj')
app = proj.targets.find { |t| t.name == 'App' } or abort 'Target App fehlt'
if proj.targets.any? { |t| t.name == 'DrMuskelWatch' }
  puts 'Watch-Ziel existiert schon'; exit 0
end
w = proj.new_target(:application, 'DrMuskelWatch', :watchos, '10.0', nil, :swift)
grp = proj.main_group.new_group('DrMuskelWatch', 'DrMuskelWatch')
Dir.glob("#{SRC}/*.swift").sort.each { |f| w.source_build_phase.add_file_reference(grp.new_reference(File.basename(f))) }
w.resources_build_phase.add_file_reference(grp.new_reference('foods.json'))
assets = grp.new_reference('Assets.xcassets')
w.resources_build_phase.add_file_reference(assets)
# Berechtigungstexte, Siri-Sätze auf Deutsch und Englisch
%w[InfoPlist Localizable AppShortcuts].each do |t|
  vg = grp.new_variant_group("#{t}.strings")
  %w[de en].each { |l| r = vg.new_reference("#{l}.lproj/#{t}.strings"); r.name = l; r.last_known_file_type = 'text.plist.strings' }
  w.resources_build_phase.add_file_reference(vg)
end
grp.new_reference('Info.plist')
grp.new_reference('DrMuskelWatch.entitlements')
w.build_configurations.each do |c|
  b = c.build_settings
  b['PRODUCT_BUNDLE_IDENTIFIER'] = 'com.drmuskelcoach.app.watchkitapp'
  b['PRODUCT_NAME'] = 'DrMuskelWatch'
  b['INFOPLIST_FILE'] = 'DrMuskelWatch/Info.plist'
  b['GENERATE_INFOPLIST_FILE'] = 'NO'
  b['CODE_SIGN_ENTITLEMENTS'] = 'DrMuskelWatch/DrMuskelWatch.entitlements'
  b['CODE_SIGN_STYLE'] = 'Automatic'
  b['SDKROOT'] = 'watchos'
  b['SUPPORTED_PLATFORMS'] = 'watchos watchsimulator'
  b['TARGETED_DEVICE_FAMILY'] = '4'
  b['WATCHOS_DEPLOYMENT_TARGET'] = '10.0'
  b['SWIFT_VERSION'] = '5.0'
  b['ASSETCATALOG_COMPILER_APPICON_NAME'] = 'AppIcon'
  b['SKIP_INSTALL'] = 'YES'
  b['APP_SHORTCUTS_ENABLE_FLEXIBLE_MATCHING'] = 'YES'   # Siri versteht auch ähnliche Sätze
  b['ENABLE_PREVIEWS'] = 'NO'
  b['LD_RUNPATH_SEARCH_PATHS'] = ['$(inherited)', '@executable_path/Frameworks']
  b['MARKETING_VERSION'] = '1.0'
  b['CURRENT_PROJECT_VERSION'] = '1'
end
# In die iPhone-App einbetten
app.add_dependency(w)
phase = app.new_copy_files_build_phase('Embed Watch Content')
phase.dst_subfolder_spec = '16'
phase.dst_path = '$(CONTENTS_FOLDER_PATH)/Watch'
bf = phase.add_file_reference(w.product_reference, true)
bf.settings = { 'ATTRIBUTES' => ['RemoveHeadersOnCopy'] }
proj.save
puts 'Watch-App eingebunden'
