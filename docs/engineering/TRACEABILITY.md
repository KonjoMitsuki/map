# 要求トレーサビリティ

**使い方：** 機能IDの行から外部IF／DFD過程→コード→試験ID→残課題をたどる。[DCD・外部IF](EXTERNAL_DESIGN.md)、[DFDと辞書](DATA_FLOW.md)、[SC・プログラム仕様](INTERNAL_DESIGN.md)、[試験項目](VERIFICATION.md)。目的が同じ機能は一行にまとめ、未実装を空欄にしない。

|要求|設計・主な実装|試験・判定の境界|
|---|---|---|
|M01・M06|P1、D15/DS2、[MapCoordinator](../../App/MapCoordinator.swift)、[ViewportBookmark](../../Packages/MopedCore/Sources/MopedCore/ViewportBookmark.swift)|T-MAP・T-DEVICE。手動カメラは確認、実機方位は未確認|
|M02・M03・M07|P1、IF-MAP、[ApplePlaceSelection](../../Packages/MopedCore/Sources/MopedCore/ApplePlaceSelection.swift)、[TileRecovery](../../Packages/MopedCore/Sources/MopedCore/TileRecovery.swift)|T-MAP。Google／実回線復旧は条件未確認|
|A01〜A03|P1、D12/DS1、[MapData](../../Packages/MopedCore/Sources/MopedCore/MapData.swift)、[編集UI](../../App/MapPanels.swift)|T-MAP。実際の地点精度はT-DEVICE|
|A04・N02|P1/P4、D9/D10/D12、[MopedEligibility](../../Packages/MopedCore/Sources/MopedCore/MopedEligibility.swift)、[UserRoadExclusions](../../Packages/MopedCore/Sources/MopedCore/UserRoadExclusions.swift)|T-REG。合成データのみ。実際の規制・標識・道路との一致は未確認|
|E01・E02・S01|P2、IF-LOC・IF-DB、[LocationRecorder](../../App/LocationRecorder.swift)、[Journal](../../Packages/MopedCore/Sources/MopedCore/Journal.swift)|T-RC・T-DEVICE。ロック・再署名は未確認|
|E03・E04・E05|P1/P2、D11、[Library](../../App/Library.swift)、[Trip](../../Packages/MopedCore/Sources/MopedCore/Track.swift)|T-HIST、T-DEVICE。統計の実走照合と長期性能は未確認|
|S02|P3.1〜3.3、PS-3.2、SC-RESTORE、M1〜M8、ALG-RESTORE → [BackupFileInput](../../Packages/MopedCore/Sources/MopedCore/BackupFileInput.swift)、[Journal](../../Packages/MopedCore/Sources/MopedCore/Journal.swift)|T-BK。単独Files成功／統合結果は試験成績に分離|
|N01|P1/P4、D9/D10、[RouteEndpointSheet](../../App/RouteEndpointSheet.swift)、[OfflineRouting](../../Packages/MopedCore/Sources/MopedCore/OfflineRouting.swift)|T-END・T-ROUTE。実道路の候補は出さない|
|N03・N04・N07|P4、IF-ROUTE、[GuidanceProgress](../../Packages/MopedCore/Sources/MopedCore/GuidanceProgress.swift)、[DeviationMonitor](../../Packages/MopedCore/Sources/MopedCore/DeviationMonitor.swift)、[NavigationMapGate](../../Packages/MopedCore/Sources/MopedCore/NavigationMapGate.swift)|T-ROUTE。実音声・実GPS・実経路連携未実施|
|M04・M05・N05・N06・E06〜E08・A05・S03|Phase 5以降の拡張。実装・データ・費用は[ROADMAP](../ROADMAP.md)で別管理|本書の初期引渡し受入対象外。将来試験を策定|

**例：** バックアップの二重復元を調べるなら、S02→D7・D13・D14→PS-3.2→M3/M6とALG-RESTORE→[JournalTests](../../Packages/MopedCore/Tests/MopedCoreTests/JournalTests.swift)・[PhaseTwoTests](../../UITests/PhaseTwoTests.swift)→T-BK。静的なコード説明と操作結果を同じ証拠として数えない。

## 追加要求の追跡

N01/N02/A04 → LocalRoadPack.validate／LocalCourse.make → LocalCourseTests。N03/N04 → RoadMatch／CourseSession.observe → CourseSessionTests → NavigationConsole／NavigationPracticeTests。N07 → NavigationMapGate → MapScreen.onChange。実データの規制版・配布ゲート、再検証手順は[端末内ナビ](../LOCAL_NAVIGATION.md)。
