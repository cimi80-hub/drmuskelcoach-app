# Fügt PrivacyInfo.xcprivacy dem App-Target als Ressource hinzu
begin
  require 'xcodeproj'
rescue LoadError
  Gem.paths = { 'GEM_PATH' => "#{Gem.user_dir}:#{Gem.path.join(':')}" }
  require 'xcodeproj'
end
proj = Xcodeproj::Project.open('ios/App/App.xcodeproj')
target = proj.targets.find { |t| t.name == 'App' } or abort 'Target App fehlt'
group = proj.main_group.find_subpath('App', false) || proj.main_group
unless group.files.any? { |f| f.path == 'PrivacyInfo.xcprivacy' }
  ref = group.new_reference('PrivacyInfo.xcprivacy')
  target.resources_build_phase.add_file_reference(ref)
end
proj.save
puts 'PrivacyInfo.xcprivacy eingebunden'
