"""Health-Plugin ergänzen: saveWorkout speichert abgeschlossene Trainings (Kraft, Calisthenics,
Laufen, Gehen, Radfahren) in Apple Health, bodySamples liest die Werte einer Körperwaage."""
import glob, sys
fs=glob.glob('node_modules/@capgo/capacitor-health/ios/Sources/*/HealthPlugin.swift')
if not fs: print('Health-Plugin nicht gefunden'); sys.exit(1)
p=fs[0]; s=open(p).read()
if 'mcSaveWorkout' in s: print('schon gepatcht'); sys.exit(0)
if 'import HealthKit' not in s: s=s.replace('import Capacitor','import Capacitor\nimport HealthKit',1)
a='CAPPluginMethod(name: "isAvailable", returnType: CAPPluginReturnPromise),'
assert a in s
s=s.replace(a,a+'\n        CAPPluginMethod(name: "saveWorkout", returnType: CAPPluginReturnPromise),\n        CAPPluginMethod(name: "bodySamples", returnType: CAPPluginReturnPromise),',1)
method='''
    // mcSaveWorkout
    private let mcStore = HKHealthStore()
    @objc func saveWorkout(_ call: CAPPluginCall) {
        guard HKHealthStore.isHealthDataAvailable() else { call.reject("unavailable"); return }
        let kind = call.getString("type") ?? "strength"
        let start = Date(timeIntervalSince1970: (call.getDouble("start") ?? 0) / 1000)
        let end = Date(timeIntervalSince1970: (call.getDouble("end") ?? 0) / 1000)
        guard end > start else { call.reject("range"); return }
        let kcal = call.getDouble("kcal") ?? 0
        let meters = call.getDouble("meters") ?? 0
        var act = HKWorkoutActivityType.traditionalStrengthTraining
        var distId: HKQuantityTypeIdentifier? = nil
        switch kind {
        case "run": act = .running; distId = .distanceWalkingRunning
        case "walk": act = .walking; distId = .distanceWalkingRunning
        case "bike": act = .cycling; distId = .distanceCycling
        case "cali": act = .functionalStrengthTraining
        default: break
        }
        guard let energy = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) else { call.reject("type"); return }
        let distType: HKQuantityType? = distId.flatMap { HKQuantityType.quantityType(forIdentifier: $0) }
        var share: Set<HKSampleType> = [HKObjectType.workoutType(), energy]
        if let d = distType { share.insert(d) }
        mcStore.requestAuthorization(toShare: share, read: nil) { ok, err in
            guard ok else { call.reject(err?.localizedDescription ?? "auth"); return }
            guard self.mcStore.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { call.reject("denied"); return }
            let cfg = HKWorkoutConfiguration()
            cfg.activityType = act
            cfg.locationType = distType == nil ? .indoor : .outdoor
            let b = HKWorkoutBuilder(healthStore: self.mcStore, configuration: cfg, device: .local())
            b.beginCollection(withStart: start) { ok, err in
                guard ok else { call.reject(err?.localizedDescription ?? "begin"); return }
                var samples: [HKSample] = []
                if kcal > 0, self.mcStore.authorizationStatus(for: energy) == .sharingAuthorized {
                    samples.append(HKQuantitySample(type: energy, quantity: HKQuantity(unit: .kilocalorie(), doubleValue: kcal), start: start, end: end))
                }
                if meters > 0, let d = distType, self.mcStore.authorizationStatus(for: d) == .sharingAuthorized {
                    samples.append(HKQuantitySample(type: d, quantity: HKQuantity(unit: .meter(), doubleValue: meters), start: start, end: end))
                }
                let finish: () -> Void = {
                    b.endCollection(withEnd: end) { _, _ in
                        b.finishWorkout { w, err in
                            if let w = w { call.resolve(["uuid": w.uuid.uuidString]) }
                            else { call.reject(err?.localizedDescription ?? "finish") }
                        }
                    }
                }
                if samples.isEmpty { finish() } else { b.add(samples) { _, _ in finish() } }
            }
        }
    }

    /// Gewicht (kg), Körperfett (Anteil 0–1) und Magermasse (kg) seit „start“. „ask“ fragt vorher nach der Erlaubnis.
    @objc func bodySamples(_ call: CAPPluginCall) {
        guard HKHealthStore.isHealthDataAvailable() else { call.reject("unavailable"); return }
        let start = Date(timeIntervalSince1970: (call.getDouble("start") ?? 0) / 1000)
        let wanted: [(String, HKQuantityTypeIdentifier, HKUnit)] = [
            ("weight", .bodyMass, .gramUnit(with: .kilo)),
            ("fat", .bodyFatPercentage, .percent()),
            ("lean", .leanBodyMass, .gramUnit(with: .kilo))
        ]
        let types = wanted.compactMap { w in HKQuantityType.quantityType(forIdentifier: w.1).map { (w.0, $0, w.2) } }
        let read: () -> Void = {
            let queue = DispatchQueue(label: "mc.bodySamples"), group = DispatchGroup()
            var out: [String: Any] = [:]
            for (key, type, unit) in types {
                group.enter()
                let q = HKSampleQuery(sampleType: type, predicate: HKQuery.predicateForSamples(withStart: start, end: nil, options: []), limit: 1000,
                                      sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]) { _, samples, _ in
                    let rows: [[String: Any]]? = (samples as? [HKQuantitySample])?.map {
                        ["t": $0.startDate.timeIntervalSince1970 * 1000, "v": $0.quantity.doubleValue(for: unit), "src": $0.sourceRevision.source.name]
                    }
                    queue.async { if let r = rows { out[key] = r }; group.leave() }
                }
                self.mcStore.execute(q)
            }
            group.notify(queue: queue) { if out.isEmpty { call.reject("denied") } else { call.resolve(out) } }
        }
        guard call.getBool("ask") ?? false else { read(); return }
        mcStore.requestAuthorization(toShare: [], read: Set(types.map { $0.1 as HKObjectType })) { ok, err in
            if ok { read() } else { call.reject(err?.localizedDescription ?? "auth") }
        }
    }
'''
i=s.rstrip().rfind('}')
s=s[:i]+method+'}\n'
open(p,'w').write(s); print('gepatcht', p)
