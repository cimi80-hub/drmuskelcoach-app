# Siri-Befehl „Ernährung“ in die iPhone-App einbauen – Erkennung, Lebensmittel und Texte kommen aus der Uhr-App
begin
  require 'xcodeproj'
rescue LoadError
  Gem.paths = { 'GEM_PATH' => "#{Gem.user_dir}:#{Gem.path.join(':')}" }
  require 'xcodeproj'
end
require 'fileutils'
WATCH = 'scripts/watch/DrMuskelWatch'
DST = 'ios/App/App'
proj = Xcodeproj::Project.open('ios/App/App.xcodeproj')
app = proj.targets.find { |t| t.name == 'App' } or abort 'Target App fehlt'
group = proj.main_group.find_subpath('App', false) or abort 'Gruppe App fehlt'
if group.children.any? { |c| c.display_name == 'SiriFood.swift' }
  puts 'Siri existiert schon'; exit 0
end
{ 'SiriFood.swift' => 'scripts/siri', 'FoodEngine.swift' => WATCH }.each do |f, dir|
  FileUtils.cp("#{dir}/#{f}", "#{DST}/#{f}")
  app.source_build_phase.add_file_reference(group.new_reference(f))
end
FileUtils.cp("#{WATCH}/foods.json", "#{DST}/foods.json")
app.resources_build_phase.add_file_reference(group.new_reference('foods.json'))
%w[Localizable AppShortcuts].each do |t|
  vg = group.new_variant_group("#{t}.strings")
  %w[de en].each do |l|
    FileUtils.mkdir_p("#{DST}/#{l}.lproj")
    FileUtils.cp("#{WATCH}/#{l}.lproj/#{t}.strings", "#{DST}/#{l}.lproj/#{t}.strings")
    r = vg.new_reference("#{l}.lproj/#{t}.strings"); r.name = l; r.last_known_file_type = 'text.plist.strings'
  end
  app.resources_build_phase.add_file_reference(vg)
end
app.build_configurations.each { |c| c.build_settings['APP_SHORTCUTS_ENABLE_FLEXIBLE_MATCHING'] = 'YES' }
proj.save
puts 'Siri-Befehl eingebunden'
