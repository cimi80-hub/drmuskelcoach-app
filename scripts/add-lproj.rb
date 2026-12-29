# Bindet alle Sprachordner aus scripts/lproj (InfoPlist.strings) als lokalisierte Ressource ein – daraus liest der App Store die Sprachen der App
begin
  require 'xcodeproj'
rescue LoadError
  Gem.paths = { 'GEM_PATH' => "#{Gem.user_dir}:#{Gem.path.join(':')}" }
  require 'xcodeproj'
end
require 'fileutils'
SPRACHEN = Dir.children('scripts/lproj').map { |d| d.delete_suffix('.lproj') }.sort
SPRACHEN.each { |l| FileUtils.mkdir_p("ios/App/App/#{l}.lproj"); FileUtils.cp("scripts/lproj/#{l}.lproj/InfoPlist.strings", "ios/App/App/#{l}.lproj/InfoPlist.strings") }
proj = Xcodeproj::Project.open('ios/App/App.xcodeproj')
target = proj.targets.find { |t| t.name == 'App' } or abort 'Target App fehlt'
group = proj.main_group.find_subpath('App', false) || proj.main_group
unless group.children.any? { |c| c.isa == 'PBXVariantGroup' && c.name == 'InfoPlist.strings' }
  vg = group.new_variant_group('InfoPlist.strings')
  SPRACHEN.each { |l| r = vg.new_reference("#{l}.lproj/InfoPlist.strings"); r.name = l; r.last_known_file_type = 'text.plist.strings' }
  target.resources_build_phase.add_file_reference(vg)
end
regions = (proj.root_object.known_regions || []) | SPRACHEN | %w[Base]
proj.root_object.known_regions = regions
proj.save
puts "Sprachen eingebunden: #{regions.join(', ')}"
