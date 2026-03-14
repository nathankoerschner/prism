require 'xcodeproj'

project = Xcodeproj::Project.open('Prism.xcodeproj')
app_target = project.targets.find { |t| t.name == 'Prism' }
test_target = project.targets.find { |t| t.name == 'PrismTests' }

scheme = Xcodeproj::XCScheme.new
scheme.configure_with_targets(app_target, test_target)

# Ensure test target is in Test action
scheme.test_action.testables.clear
scheme.add_test_target(test_target)

scheme.save_as('Prism.xcodeproj', 'Prism', true)
puts 'Configured shared scheme Prism with tests.'
