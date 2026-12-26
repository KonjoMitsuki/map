import AVFoundation
import CryptoKit
import MopedCore
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class CourseConsole: ObservableObject {
    @Published private(set) var session: CourseSession?
    @Published private(set) var pack: LocalRoadPack?
    @Published private(set) var trusted=false
    @Published private(set) var demo=false
    @Published private(set) var report=""
    @Published private(set) var status=""
    @Published var voice=false { didSet { session?.voice=voice; if !voice { speaker.stopSpeaking(at:.immediate) } } }
    private let speaker=AVSpeechSynthesizer()
    // Entries must be added only AFTER source, area, original data, license and
    // directional coverage were reviewed independently. Never trust a digest in JSON.
    private static let vetted:Set<String>=[]
    private var fixtureDate=Date()
    private var fixtureStep=0
    private var lastLive:Date?
    private var request=UUID()
    private var marksAtStart:[Mark]=[]
    var active:Bool {session != nil}
    func inspect(_ url:URL) {
        guard !active else{return}
        let id=UUID();request=id; pack=nil;trusted=false;report="読み込み中…"
        Task {
            do {
                let result=try await Task.detached(priority:.userInitiated) { ()->(LocalRoadPack,String) in
                    let scoped=url.startAccessingSecurityScopedResource();defer {if scoped {url.stopAccessingSecurityScopedResource()}}
                    guard url.isFileURL else {throw LocalRoadPack.PackError.source}
                    let raw=try LocalRoadPack.read(url)
                    return (try .decode(raw),SHA256.hash(data:raw).map{String(format:"%02x",$0)}.joined())
                }.value
                guard request==id,!active else{return}
                pack=result.0
                trusted=result.0.availability(origin:.file,vettedDigest:Self.vetted.contains(result.1),at:.now) == .approvedOffline
                report=trusted ? "収録範囲と出典を照合済み":"内容は表示できます。検証済み配布物と一致しないか期限切れのため、実道案内には使えません。"
            } catch { if request==id {report="読み込めません。形式、容量（8 MiB以下）、出典と道路のつながりを確認してください。"} }
        }
    }
    func beginPractice(map:MapCoordinator) {
        guard !active else{return}
        do {
            let p=LocalRoadPack.demonstration;fixtureDate=Date();fixtureStep=0
            let s=try CourseSession(pack:p,from:1,to:4,at:fixtureDate)
            // The practice schematic stays in its own surface; no fixture coordinates go to Maps.
            guard map.beginGuidance(on:[map.settings.background]) else{return}
            request=UUID();demo=true;session=s;session?.voice=voice;status="練習中"
            sample(p.nodes[0].point)
        } catch {status="練習用データを開けませんでした。"}
    }
    func beginLive(map:MapCoordinator,marks:[Mark]) {
        guard !active,trusted,let pack,!pack.synthetic,map.settings.background == .blank,
              let a=map.endpoints.origin,let b=map.endpoints.destination,
              [a,b].allSatisfy({ stop in
                switch stop.source {case .user,.current,.mapCenter(.blank):return true;default:return false}
              }),
              let from=LocalCourse.node(near:a.point,in:pack,accuracy:5),
              let to=LocalCourse.node(near:b.point,in:pack,accuracy:5) else{status="白地図で、対象地域の確認済み交差点を指定してください。";return}
        let exclusions=UserRoadExclusions.resolve(marks,bindings:[],graphRevision:pack.revision,knownEdges:Set(pack.edges.map(\.id)))
        guard exclusions.unresolved.isEmpty else{status="道路と照合できない回避対象があるため案内できません。";return}
        do {
            let s=try CourseSession(pack:pack,from:from,to:to,at:.now,excluding:exclusions.blockedEdges)
            guard map.beginGuidance(on:[.blank]) else{return}
            lastLive = .now;marksAtStart=marks.filter{$0.kind == .prohibited};demo=false;session=s;session?.voice=voice;status="現在地の照合を待っています。"
        } catch {status="指定した範囲と向きで、規制を確認できた経路がありません。"}
    }
    func checkMarks(_ marks:[Mark]) {
        guard active,!demo else{return}
        if marksAtStart != marks.filter({$0.kind == .prohibited}) {stop("回避対象が変更されたため停止しました。")}
    }
    func live(_ fix:Fix?) {
        guard active,!demo else{return}
        guard let fix else{stop("現在地が使えないため案内を停止しました。");return}
        if fix.isValid,fix.accuracy<=20,(0...10).contains(Date().timeIntervalSince(fix.time)) {lastLive=fix.time}
        feed(fix,now:.now)
    }
    func checkFreshness() {
        guard active,!demo,let stamp=lastLive else{return}
        if Date().timeIntervalSince(stamp)>10 {stop("有効な現在地を10秒以上確認できず、案内を停止しました。")}
    }
    private func sample(_ p:GeoPoint) {fixtureDate=fixtureDate.addingTimeInterval(1);feed(Fix(time:fixtureDate,point:p,accuracy:3),now:fixtureDate)}
    func next() {
        guard demo,let s=session,s.outcome != .arrived,s.outcome != .stopped else{return}
        // Synthesize positions on the ACTUAL replacement route, not scripted UI strings.
        let i=s.index,a=s.course.shape[i],b=s.course.shape[i+1]
        if s.guidancePoint==b && i+2<s.course.shape.count {
            let next=s.course.shape[i+2];sample(GeoPoint(b.latitude+0.65*(next.latitude-b.latitude),b.longitude+0.65*(next.longitude-b.longitude)))
        } else if fixtureStep%2==0 && s.guidancePoint != b {
            sample(GeoPoint((a.latitude+b.latitude)/2,(a.longitude+b.longitude)/2))
        } else {sample(b)}
        fixtureStep+=1
    }
    func depart() {
        guard demo,active else{return}
        let detour=LocalRoadPack.demonstration.nodes.first{$0.id==5}!.point
        for _ in 0..<3 {sample(detour)}
        fixtureStep=0
    }
    private func feed(_ fix:Fix,now:Date) {
        guard var s=session else{return};s.voice=voice;s.observe(fix,now:now);session=s
        switch s.outcome {case .waiting:status="位置を確認中。案内を保留します。"; speaker.stopSpeaking(at:.immediate)
        case .replanned:status="逸脱を確認し、経路を再探索しました。";speaker.stopSpeaking(at:.immediate)
        case .matched:status=demo ? "練習中":"案内中"
        case .arrived:status="目的地に到着しました。"
        case .stopped:stop("確認できる経路がないため案内を停止しました。");return}
        if voice,let m=s.spoken {speaker.stopSpeaking(at:.immediate);let u=AVSpeechUtterance(string:Self.text(m));u.voice=AVSpeechSynthesisVoice(language:"ja-JP");speaker.speak(u)}
    }
    static func text(_ m:GuidanceProgress.Maneuver)->String {
        switch m {case .left:"次の交差点を左折";case .right:"次の交差点を右折";case .straight:"次の交差点を直進";case .arrive:"目的地に到着"}
    }
    func stop(_ reason:String="案内を終了しました。") {speaker.stopSpeaking(at:.immediate);session=nil;demo=false;marksAtStart=[];status=reason}
}

struct NavigationConsole: View {
    @ObservedObject var console:CourseConsole
    @ObservedObject var map:MapCoordinator
    @ObservedObject var recorder:LocationRecorder
    @ObservedObject var library:Library
    @State private var choosing=false
    var body:some View {
        List {
            if let s=console.session {
                Section(console.demo ? "練習：架空の道路":"端末内の経路") {
                    CourseDiagram(course:s.course,point:s.guidancePoint).frame(height:155)
                    Text(console.status).accessibilityIdentifier("course.status")
                    if let d=s.display {
                        Text(d.next == .arrive && !d.arrived ? "目的地まで":CourseConsole.text(d.next)).font(.title2)
                        Text("次まで \(Int(d.metersToManeuver.rounded())) m　残り \(Int(d.remainingMeters.rounded())) m")
                        Text("到着見込 \(d.arrivalEstimate.formatted(date:.omitted,time:.shortened))")
                    }
                    Toggle("日本語の音声案内",isOn:$console.voice)
                    if console.demo && s.outcome != .arrived {
                        Button("次の地点へ進む"){console.next()}
                        Button("別の道に逸れる"){console.depart()}
                    }
                    Button("案内を終了",role:.destructive){console.stop();map.clearNavigationPreparation()}
                }
            } else {
                Section("練習") {
                    Button("架空コースで案内を試す"){console.beginPractice(map:map)}
                    Text("位置情報を使いません。停車中に操作してください。")
                    if !console.status.isEmpty {Text(console.status)}
                }
                Section("実際の道路パック") {
                    Button("ファイルから確認"){choosing=true}
                    if !console.report.isEmpty {Text(console.report)}
                    if let p=console.pack {Text(p.title);Text("交差点 \(p.nodes.count)・方向別区間 \(p.edges.count)")
                        ForEach(p.sources.indices,id:\.self){i in let s=p.sources[i];Text("\(s.attribution)（\(s.license)）\n\(s.revision) ／ 期限 \(s.validUntil.formatted(date:.numeric,time:.omitted))")}
                    }
                    if console.trusted {Button("白地図で案内を開始"){console.beginLive(map:map,marks:library.marks);if console.active {recorder.request(.navigation)}}}
                    else {Text("この版に検証済みの実道路パックは収録していません。")}
                }
            }
        }.navigationTitle("端末内ナビ")
        .fileImporter(isPresented:$choosing,allowedContentTypes:[.json]) { result in
            if case let .success(url)=result {console.inspect(url)}
        }
    }
}
private struct CourseDiagram:View {
    let course:LocalCourse,point:GeoPoint?
    var body:some View {
        Canvas { ctx,size in
            let ns=course.shape
            guard let top=ns.map(\.latitude).max(),let bottom=ns.map(\.latitude).min(),let left=ns.map(\.longitude).min(),let right=ns.map(\.longitude).max() else{return}
            let k=min((size.width-26)/max(0.00001,right-left),(size.height-26)/max(0.00001,top-bottom))
            func xy(_ p:GeoPoint)->CGPoint {CGPoint(x:size.width/2+(p.longitude-(left+right)/2)*k,y:size.height/2-(p.latitude-(top+bottom)/2)*k)}
            var line=Path();line.addLines(ns.map(xy));ctx.stroke(line,with:.color(.indigo),lineWidth:5)
            for n in ns {let p=xy(n);ctx.fill(Path(ellipseIn:CGRect(x:p.x-4,y:p.y-4,width:8,height:8)),with:.color(.primary))}
            if let point {let p=xy(point);ctx.fill(Path(ellipseIn:CGRect(x:p.x-7,y:p.y-7,width:14,height:14)),with:.color(.orange))}
        }.accessibilityLabel("経路の模式図")
    }
}
