## ADDED Requirements
### Requirement: Browser project target
Build Settings SHALL offer WebGPU HTML for trusted clean 2D and 3D gameplay projects and distinguish it from mini-games.
#### Scenario: Browser export
- **WHEN** the user selects Web and explicitly chooses Build
- **THEN** export the game using WebGPU with no desktop backend flags and show the resulting location
#### Scenario: Unsupported or dirty
- **WHEN** gameplay, the exporter or required saved state is missing
- **THEN** no export starts
#### Scenario: Copy the latest export directory
- **WHEN** the user returns to a successfully built Web or mini-game target
- **THEN** display that target's last successful local folder and allow copying the path only by explicit button press, never trust unrelated output
#### Scenario: Navigation
- **WHEN** switching targets or opening Post Processing
- **THEN** do not compile or launch a project and do not change the selected Windows graphics API
