import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ProviderRegisterView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var model: ProviderRegistrationModel
    @State private var leave = false
    @State private var importingProof = false
    @State private var pickedPhotos: [PhotosPickerItem] = []
    @State private var importingPhotos = false
    @State private var geocoding: Task<Void, Never>?
    @State private var startDate = ExploreDate.today
    @State private var endDate = ExploreDate.today
    @State private var createdID: Int64?
    @State private var optionsRetry = 0
    @State private var openRetry = 0
    @State private var deletingProofID: Int64?

    init(model: ProviderModel) {
        _model = State(initialValue: ProviderRegistrationModel(workspace: model))
    }

    private let titles = ["기본 정보", "시설·활동", "일정·요금", "첨부 자료", "확인"]
    private var step: Int { model.workspace.step }
    private var busy: Bool { model.workspace.submitting || model.locating || importingPhotos }
    private var maxDay: Date { ExploreDate.adding(365, to: ExploreDate.today) }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                if model.ready {
                    if !model.draft.outcomeUnknown {
                        stepHeader
                    }

                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            if model.draft.outcomeUnknown {
                                reconcile
                            } else {
                                switch step {
                                case 0: basics
                                case 1: choices
                                case 2: schedule
                                case 3: attachments
                                default: summary
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, DsSpace.gutter)
                        .padding(.vertical, 20)
                    }
                    .id(step)
                    .dsScrollEdgeEffect(.all)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if !model.draft.outcomeUnknown {
                        DsBottomCta {
                            if let error = model.error {
                                Text(error)
                                    .dsTypography(DsType.captionMedium)
                                    .foregroundStyle(DsColor.danger)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            if let progress = model.progress {
                                Text("첨부 파일 올리는 중 \(progress)")
                                    .dsTypography(DsType.caption)
                                    .foregroundStyle(DsColor.textSub)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            } else if busy {
                                Text(
                                    model.locating
                                        ? "주소에서 좌표 찾는 중"
                                        : (importingPhotos ? "선택한 사진을 확인하는 중" : "처리 중")
                                )
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.textSub)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }

                            DsPrimaryButton(step == 4 ? "저장하고 첨부 업로드" : "다음", enabled: !busy, loading: busy) {
                                advance()
                            }

                            let secondaryTitle = step == 0
                                ? (model.draft.spaceID != nil ? "수정 그만두기" : "작성 중 나가기")
                                : (step == 4 ? "첨부 자료 수정" : "이전")
                            DsButton(
                                secondaryTitle,
                                style: .ghost,
                                enabled: !model.workspace.submitting && !importingPhotos
                            ) {
                                if step == 0 {
                                    leave = true
                                } else if step == 4 {
                                    model.error = nil
                                    model.workspace.step = 3
                                } else {
                                    model.error = nil
                                    model.workspace.back()
                                }
                            }
                        }
                    }
                } else if let error = model.startupError {
                    DsErrorState(
                        message: error,
                        title: "작성 내용을 불러오지 못했어요",
                        onRetry: { openRetry += 1 }
                    )
                    .padding(.horizontal, DsSpace.gutter)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if !model.confirmingReplacement {
                    VStack(spacing: 12) {
                        DsSpinner(size: 28, color: DsColor.point)
                        Text("작성 내용을 불러오는 중")
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DsColor.bg.ignoresSafeArea())
            .disabled(busy)

            if leave {
                DsDialog(
                    title: model.draft.outcomeUnknown
                        ? "제출 결과를 확인해 주세요"
                        : (model.draft.spaceID != nil ? "공간 수정을 나갈까요?" : "작성을 그만두고 나갈까요?"),
                    message: leaveTitle,
                    confirmLabel: "기기에 저장하고 나가기",
                    confirmTypography: DsType.labelBold,
                    dismissLabel: "계속 작성",
                    onConfirm: {
                        leave = false
                        geocoding?.cancel()
                        model.saveAndExit()
                    },
                    onDismiss: {
                        leave = false
                    }
                )
            }

            if model.confirmingReplacement {
                DsDialog(
                    title: "작성 중인 내용을 바꿀까요?",
                    message: "저장한 작성 내용이 있어요. 선택한 공간으로 바꿀까요?",
                    confirmLabel: "작성 내용 교체",
                    dismissLabel: "취소",
                    destructive: true,
                    onConfirm: {
                        model.confirmingReplacement = false
                        Task { await model.open(replace: true) }
                    },
                    onDismiss: {
                        model.confirmingReplacement = false
                        model.workspace.back()
                    }
                )
            }

            if let proofID = deletingProofID {
                DsDialog(
                    title: "이 증빙을 삭제할까요?",
                    message: "삭제하면 되돌릴 수 없고, 공개 중인 공간은 다시 검수를 받아요.",
                    confirmLabel: "삭제",
                    dismissLabel: "취소",
                    destructive: true,
                    onConfirm: {
                        deletingProofID = nil
                        Task { await model.deleteSavedProof(proofID: proofID) }
                    },
                    onDismiss: { deletingProofID = nil }
                )
            }
        }
        .environment(\.calendar, ExploreDate.calendar)
        .environment(\.timeZone, ExploreDate.calendar.timeZone)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle(model.draft.spaceID == nil ? "공간 등록" : "공간 수정")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    if !model.ready {
                        model.workspace.step = 0
                        model.workspace.back()
                    } else if step == 0 || model.draft.outcomeUnknown {
                        leave = true
                    } else {
                        model.error = nil
                        model.workspace.back()
                    }
                } label: {
                    Label("뒤로", systemImage: "chevron.backward")
                }
                .disabled(model.workspace.submitting || importingPhotos)
            }
            if model.ready {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("나가기") { leave = true }
                        .disabled(busy)
                }
            }
        }
        .task(id: openRetry) {
            model.startupError = nil
            await model.open()
        }
        .task(id: optionsRetry) { await model.loadOptions() }
        .onDisappear { geocoding?.cancel() }
        .fileImporter(isPresented: $importingProof, allowedContentTypes: [.pdf, .jpeg, .png]) { result in
            importProof(result)
        }
        .onChange(of: pickedPhotos) { _, items in
            if !items.isEmpty { loadPhotos(items) }
        }
    }

    private var stepHeader: some View {
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                ForEach(0..<titles.count, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(index <= step ? DsColor.point : DsColor.surface)
                        .frame(maxWidth: .infinity)
                        .frame(height: 4)
                }
            }
            HStack(spacing: 4) {
                ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                    Text(title)
                        .dsTypography(index == step ? DsType.captionMedium : DsType.caption)
                        .foregroundStyle(index == step ? DsColor.pointText : DsColor.textSub)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    if index < titles.count - 1 {
                        Spacer(minLength: 0)
                    }
                }
            }
        }
        .padding(.horizontal, DsSpace.gutter)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(step + 1)/5단계 · \(titles[step])")
        .accessibilityAddTraits(.isHeader)
    }

    private var leaveTitle: String {
        if model.draft.outcomeUnknown { return "요청 결과를 확인하지 못했어요. 내 공간에서 등록·첨부 내역을 확인해 주세요" }
        if model.draft.spaceID != nil { return "이미 저장된 내용은 그대로예요. 나머지는 공간 수정에서 이어서 할 수 있어요" }
        return "작성 내용을 이 기기에 저장할까요?"
    }

    private var basics: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("공간의 기본 정보를\n알려 주세요")
                .dsTypography(DsType.display)
                .foregroundStyle(DsColor.text)

            DsInputField(
                text: bounded(\.name, limit: 60),
                label: "공간명 (최대 60자)",
                placeholder: "예: 배곧 햇살 공방"
            ) {
                Text("\(model.draft.name.utf16.count) / 60")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }

            DsInputField(
                text: bounded(\.description, limit: 2000),
                label: "공간 소개 (최대 2,000자)",
                placeholder: "공간의 특징, 분위기, 추천 활동을 적어 주세요",
                helper: "\(model.draft.description.utf16.count) / 2,000",
                singleLine: false,
                minHeight: 112
            )

            DsInputField(
                text: bounded(\.buildingName, limit: 60),
                label: "건물 이름 (선택)",
                placeholder: "예: 배곧센트럴프라자"
            )

            DsInputField(
                text: bounded(\.unitNumber, limit: 30),
                label: "호실 (선택)",
                placeholder: "예: 203호"
            )

            DsInputField(
                text: bounded(\.address, limit: 200),
                label: "도로명 주소",
                placeholder: "예: 경기도 시흥시 서울대학로 123"
            )
            .onChange(of: model.draft.address) {
                model.draft.latitude = ""
                model.draft.longitude = ""
                model.geocodeError = nil
            }

            coordinatesCard

            let metricLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
                : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
            metricLayout {
                DsInputField(
                    text: bounded(\.area, limit: 10, keyboard: .decimal),
                    label: "전용 면적 (㎡)",
                    placeholder: "예: 42.5",
                    keyboardType: .decimalPad
                )

                DsInputField(
                    text: bounded(
                        \.capacity,
                        limit: 3,
                        keyboard: .digits,
                        hint: "최대 수용 인원은 1~500명, 숫자로 입력해 주세요"
                    ),
                    label: "최대 수용 인원 (선택)",
                    placeholder: "예: 12",
                    keyboardType: .numberPad
                )
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("건축물 용도 (필수)")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                let buildingOptions = mergedSingleOptions(
                    model.options?.buildingUses ?? [],
                    current: model.draft.buildingUse
                )
                DsFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(buildingOptions, id: \.code) { option in
                        let selected = model.draft.buildingUse == option.code
                        DsChip(option.label, selected: selected) {
                            model.draft.buildingUse = selected ? "" : option.code
                            model.error = nil
                        }
                    }
                }
                if model.draft.buildingUse == "ETC" {
                    DsInputField(
                        text: bounded(
                            \.buildingUseEtc,
                            limit: 50,
                            hint: "기타 건축물 용도는 50자까지 쓸 수 있어요"
                        ),
                        label: "기타 건축물 용도",
                        placeholder: "예: 공방, 스튜디오, 소규모 갤러리"
                    ) {
                        Text("\(model.draft.buildingUseEtc.utf16.count) / 50")
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                    }
                    .padding(.top, 4)
                }
            }

            optionsStatus

            DsInfoNote("증빙 서류는 4단계에서 선택해요. 등기사항증명서나 임대차계약서 중 하나가 필요해요.")
        }
    }

    private var coordinatesCard: some View {
        let hasCoords = ProviderRules.coordinate(model.draft.latitude, limit: 90) != nil
            && ProviderRules.coordinate(model.draft.longitude, limit: 180) != nil

        return VStack(alignment: .leading, spacing: 10) {
            Text("공간 위치 좌표")
                .dsTypography(DsType.labelBold)
                .foregroundStyle(DsColor.text)

            if model.locating {
                HStack(spacing: 8) {
                    DsSpinner(size: 16, color: DsColor.point)
                    Text("주소로 위치 좌표를 찾고 있어요...")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                }
            } else if let geocodeError = model.geocodeError {
                Text(geocodeError)
                    .dsTypography(DsType.captionMedium)
                    .foregroundStyle(DsColor.danger)
            } else if hasCoords {
                Text("위치 좌표 확인됨 (\(model.draft.latitude), \(model.draft.longitude))")
                    .dsTypography(DsType.captionMedium)
                    .foregroundStyle(DsColor.success)
            } else {
                Text("도로명 주소를 입력하고 좌표를 찾거나, 다음을 누르면 자동으로 위치를 확인해요.")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }

            let coordButtonLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 8))
            coordButtonLayout {
                DsCompactButton(
                    model.locating
                        ? "좌표 찾는 중..."
                        : (hasCoords ? "위치 좌표 다시 찾기" : "주소로 위치 좌표 찾기"),
                    enabled: !busy && !model.draft.address.trimmed.isEmpty
                ) {
                    locate(advance: false)
                }

                let manualLabel = model.manualCoordinates
                    ? "직접 입력 접기"
                    : (hasCoords ? "좌표 직접 수정" : "좌표 직접 입력")
                Button {
                    model.manualCoordinates.toggle()
                } label: {
                    Text(manualLabel)
                        .dsTypography(DsType.captionBold)
                        .foregroundStyle(busy ? DsColor.textSub : DsColor.pointText)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                }
                .buttonStyle(DsPressButtonStyle(cornerRadius: 12))
                .disabled(busy)
            }

            if model.manualCoordinates {
                DsInputField(
                    text: bounded(\.latitude, limit: 25),
                    label: "위도",
                    placeholder: "예: 37.3517",
                    keyboardType: .numbersAndPunctuation
                )
                DsInputField(
                    text: bounded(\.longitude, limit: 25),
                    label: "경도",
                    placeholder: "예: 126.7428",
                    keyboardType: .numbersAndPunctuation
                )
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("시설과 허용 활동을\n선택해 주세요")
                    .dsTypography(DsType.display)
                    .foregroundStyle(DsColor.text)
                Text("활동은 한 개 이상 선택해 주세요.")
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.textSub)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("허용 활동 (필수)")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                let activities = mergedOptions(
                    model.options?.activityTypes ?? [],
                    selected: model.draft.activities
                )
                DsFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(activities, id: \.code) { option in
                        let selected = model.draft.activities.contains(option.code)
                        DsChip(option.label, selected: selected) {
                            if selected { model.draft.activities.remove(option.code) }
                            else { model.draft.activities.insert(option.code) }
                            model.error = nil
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("상권 테마 (선택)")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                let themeOptions = mergedSingleOptions(
                    model.options?.commercialThemes ?? [],
                    current: model.draft.theme
                )
                DsFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(themeOptions, id: \.code) { option in
                        let selected = model.draft.theme == option.code
                        DsChip(option.label, selected: selected) {
                            model.draft.theme = selected ? "" : option.code
                            model.error = nil
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("보유 시설 (선택)")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                let facilities = mergedOptions(
                    model.options?.facilities ?? [],
                    selected: model.draft.facilities
                )
                DsFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(facilities, id: \.code) { option in
                        let selected = model.draft.facilities.contains(option.code)
                        DsChip(option.label, selected: selected) {
                            if selected { model.draft.facilities.remove(option.code) }
                            else { model.draft.facilities.insert(option.code) }
                            model.error = nil
                        }
                    }
                }
                optionsStatus
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("빌려주는 비품 (선택) \(model.draft.equipment.count) / 20")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)

                ForEach(Array(model.draft.equipment.enumerated()), id: \.element.id) { index, row in
                    HStack(alignment: .bottom, spacing: 8) {
                        DsInputField(
                            text: equipment(row.id, \.name, limit: 40),
                            label: "비품 \(index + 1) 이름",
                            placeholder: "예: 접이식 테이블"
                        )
                        DsInputField(
                            text: equipment(row.id, \.quantity, limit: 3, digits: true),
                            label: "수량",
                            placeholder: "1",
                            keyboardType: .numberPad
                        )
                        .frame(width: 96)
                        DsIconButton(
                            .trash,
                            accessibilityLabel: "비품 \(index + 1) 삭제",
                            tint: DsColor.danger
                        ) {
                            model.draft.equipment.removeAll { $0.id == row.id }
                        }
                    }
                }

                DsCompactButton("비품 추가") {
                    if model.draft.equipment.count < 20 { model.draft.equipment.append(.init()) }
                    else { model.error = "비품은 20줄까지 적을 수 있어요" }
                }
            }
        }
    }

    private var schedule: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("일정과 요금을\n정해 주세요")
                    .dsTypography(DsType.display)
                    .foregroundStyle(DsColor.text)
                Text("공개할 기본 이용 조건이에요.")
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.textSub)
            }

            let priceHelper: String? = {
                let formatted = DsWonFormatter.format(model.draft.dailyPrice)
                return formatted.isEmpty ? nil : formatted
            }()
            DsInputField(
                text: bounded(\.dailyPrice, limit: 10, keyboard: .digits),
                label: "1일 기본 요금 (원)",
                placeholder: "예: 50000",
                helper: priceHelper,
                helperColor: DsColor.pointText,
                keyboardType: .numberPad
            )

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("가격 협의 가능")
                        .dsTypography(DsType.bodyStrong)
                        .foregroundStyle(DsColor.text)
                    Text(
                        model.draft.negotiable
                            ? "이용자가 다른 금액을 제안할 수 있어요"
                            : "이용자는 정가로만 신청할 수 있어요"
                    )
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                DsSwitch(isOn: draftBinding(\.negotiable))
            }
            .frame(minHeight: 56)

            VStack(alignment: .leading, spacing: 12) {
                Text("이용 가능 날짜 \(model.draft.dates.count)일")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)

                DatePicker("시작일", selection: $startDate, in: ExploreDate.today...maxDay, displayedComponents: .date)
                    .dsTypography(DsType.bodyStrong)
                    .foregroundStyle(DsColor.text)
                    .onChange(of: startDate) { if endDate < startDate { endDate = startDate } }

                DatePicker("종료일", selection: $endDate, in: ExploreDate.today...maxDay, displayedComponents: .date)
                    .dsTypography(DsType.bodyStrong)
                    .foregroundStyle(DsColor.text)

                let actionLayout = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 8))
                actionLayout {
                    DsCompactButton("선택한 기간으로 교체") {
                        if startDate > endDate { model.error = "종료일은 시작일 이후로 선택해 주세요"; return }
                        let days = ProviderRules.dates(from: startDate, through: endDate)
                        guard days.count <= 366 else { model.error = "이용 가능 날짜는 366일까지 고를 수 있어요"; return }
                        model.draft.dates = days
                        model.error = nil
                    }

                    if !model.draft.dates.isEmpty {
                        DsCompactButton("날짜 비우기", style: .secondary, destructive: true) {
                            model.draft.dates = []
                        }
                    }
                }

                let ranges = ProviderRules.dateRanges(model.draft.dates)
                if ranges.isEmpty {
                    Text("설정된 날짜가 없어요")
                        .dsTypography(DsType.caption)
                        .foregroundStyle(DsColor.textSub)
                } else {
                    DsFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(ranges, id: \.self) { range in
                            Text(ProviderRules.dateLabel(range))
                                .dsTypography(DsType.captionMedium)
                                .foregroundStyle(DsColor.text)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(DsColor.surfaceRaised, in: Capsule())
                                .overlay {
                                    Capsule().strokeBorder(DsColor.line, lineWidth: 1)
                                }
                        }
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))

            DsInputField(
                text: bounded(\.rules, limit: 2000),
                label: "이용 수칙 (선택)",
                placeholder: "입실·퇴실 시간, 정리 안내 등을 적어 주세요",
                singleLine: false,
                minHeight: 100
            )
        }
    }

    private var attachments: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("제공 권한 증빙을\n선택해 주세요")
                    .dsTypography(DsType.display)
                    .foregroundStyle(DsColor.text)
                Text("증빙은 관리자 검수에만 쓰고 외부에 공개하지 않아요.")
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.textSub)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("증빙 종류")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                let proofChoices = mergedSingleOptions(ProviderDraft.proofChoices, current: model.draft.proofType)
                DsFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(proofChoices, id: \.code) { option in
                        let selected = model.draft.proofType == option.code
                        DsChip(option.label, selected: selected) {
                            model.draft.proofType = selected ? "" : option.code
                            model.error = nil
                        }
                    }
                }
            }

            let savedProofs = model.space?.proofs ?? []
            if !savedProofs.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("저장된 권한 증빙 \(savedProofs.count)개")
                        .dsTypography(DsType.labelBold)
                        .foregroundStyle(DsColor.text)
                    ForEach(savedProofs, id: \.id) { proof in
                        let typeLabel = ProviderDraft.proofChoices.first { $0.code == proof.proofType }?.label ?? "저장된 증빙"
                        let detail = [typeLabel, proof.originalName].compactMap { $0?.trimmed }.filter { !$0.isEmpty }.joined(separator: " · ")
                        HStack(spacing: 8) {
                            DsIcon(.doc, size: 16, color: DsColor.textSub)
                            Text(detail)
                                .dsTypography(DsType.captionMedium)
                                .foregroundStyle(DsColor.text)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button("삭제") {
                                deletingProofID = proof.id
                            }
                            .dsTypography(DsType.captionMedium)
                            .foregroundStyle(DsColor.danger)
                            .frame(minHeight: 44)
                            .disabled(model.workspace.submitting)
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.sm))
            }

            if let proof = model.draft.proof {
                HStack(spacing: 10) {
                    DsIcon(.doc, size: 20, color: DsColor.text)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(proof.name)
                            .dsTypography(DsType.bodyMedium)
                            .foregroundStyle(DsColor.text)
                        if model.attachments[proof.id] == nil {
                            Text("파일을 다시 선택해 주세요")
                                .dsTypography(DsType.caption)
                                .foregroundStyle(DsColor.danger)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    DsIconButton(.trash, accessibilityLabel: "선택한 증빙 삭제", tint: DsColor.danger) {
                        model.removeProof()
                    }
                }
                .padding(12)
                .background(DsColor.surfaceRaised, in: RoundedRectangle(cornerRadius: DsRadius.sm))
                .overlay {
                    RoundedRectangle(cornerRadius: DsRadius.sm)
                        .strokeBorder(DsColor.line, lineWidth: 1)
                }
            }

            Button {
                importingProof = true
            } label: {
                dashedUploadRow(
                    label: model.draft.proof == nil ? "증빙 파일 추가" : "증빙 파일 변경",
                    enabled: !busy
                )
            }
            .buttonStyle(DsPressButtonStyle(cornerRadius: 14))
            .disabled(busy)

            VStack(alignment: .leading, spacing: 10) {
                Text("현장 사진")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)

                ForEach(Array(model.draft.existingPhotoIDs.enumerated()), id: \.element) { index, id in
                    let url = model.space?.photos.first(where: { $0.id == id })?.url
                    HStack(spacing: 10) {
                        DsImage(
                            url: ExploreFormat.media(url),
                            contentDescription: "저장된 사진 \(index + 1)",
                            cornerRadius: 8
                        )
                        .frame(width: 60, height: 48)

                        Text(index == 0 ? "저장된 사진 1 (대표)" : "저장된 사진 \(index + 1)")
                            .dsTypography(DsType.bodyMedium)
                            .foregroundStyle(DsColor.text)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Button {
                            guard index > 0, index < model.draft.existingPhotoIDs.count else { return }
                            model.draft.existingPhotoIDs.swapAt(index, index - 1)
                        } label: {
                            Image(systemName: "arrow.up")
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(index == 0 ? DsColor.inactive : DsColor.text)
                        .disabled(index == 0)
                        .accessibilityLabel("사진을 위로 이동")

                        Button {
                            guard index + 1 < model.draft.existingPhotoIDs.count else { return }
                            model.draft.existingPhotoIDs.swapAt(index, index + 1)
                        } label: {
                            Image(systemName: "arrow.down")
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(index + 1 >= model.draft.existingPhotoIDs.count ? DsColor.inactive : DsColor.text)
                        .disabled(index + 1 >= model.draft.existingPhotoIDs.count)
                        .accessibilityLabel("사진을 아래로 이동")

                        DsIconButton(.trash, accessibilityLabel: "저장된 사진 삭제", tint: DsColor.danger) {
                            model.draft.existingPhotoIDs.removeAll { $0 == id }
                        }
                    }
                    .padding(10)
                    .background(DsColor.surfaceRaised, in: RoundedRectangle(cornerRadius: DsRadius.sm))
                    .overlay {
                        RoundedRectangle(cornerRadius: DsRadius.sm)
                            .strokeBorder(DsColor.line, lineWidth: 1)
                    }
                }

                ForEach(model.draft.photos) { photo in
                    HStack(spacing: 10) {
                        if let data = model.attachments[photo.id], let image = UIImage(data: data) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 60, height: 48)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        Text(model.attachments[photo.id] == nil ? "\(photo.name) · 다시 선택 필요" : photo.name)
                            .dsTypography(DsType.bodyMedium)
                            .foregroundStyle(model.attachments[photo.id] == nil ? DsColor.danger : DsColor.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        DsIconButton(.trash, accessibilityLabel: "선택한 사진 삭제", tint: DsColor.danger) {
                            model.removePhoto(photo.id)
                        }
                    }
                    .padding(10)
                    .background(DsColor.surfaceRaised, in: RoundedRectangle(cornerRadius: DsRadius.sm))
                    .overlay {
                        RoundedRectangle(cornerRadius: DsRadius.sm)
                            .strokeBorder(DsColor.line, lineWidth: 1)
                    }
                }

                let selectedCount = model.draft.existingPhotoIDs.count + model.draft.photos.filter { model.attachments[$0.id] != nil }.count
                let remaining = 10 - selectedCount
                PhotosPicker(
                    selection: $pickedPhotos,
                    maxSelectionCount: max(remaining, 1),
                    matching: .images,
                    preferredItemEncoding: .current
                ) {
                    dashedUploadRow(
                        label: "현장 사진 추가 (\(selectedCount)/10)",
                        enabled: remaining > 0 && !busy
                    )
                }
                .buttonStyle(DsPressButtonStyle(cornerRadius: 14))
                .disabled(remaining < 1 || busy)

                Text("증빙 PDF·JPG·PNG 20MB · 사진 JPG·PNG·WEBP 10MB, 최대 10장. 선택한 파일은 아직 업로드하지 않아요.")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }

            DsInfoNote("검수 방식: 관리자가 주소·호실·면적·용도와 제공 권한을 확인해요.")
        }
    }

    private func dashedUploadRow(label: String, enabled: Bool) -> some View {
        HStack(spacing: 8) {
            DsIcon(.upload, size: 20, color: DsColor.textSub)
            Text(label)
                .dsTypography(DsType.label)
                .foregroundStyle(DsColor.textSub)
        }
        .opacity(enabled ? 1 : 0.4)
        .frame(maxWidth: .infinity, minHeight: 52)
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .overlay {
            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(DsColor.lineStrong, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
        }
    }

    private var summary: some View {
        let fullAddress = [model.draft.address, model.draft.buildingName, model.draft.unitNumber]
            .map(\.trimmed)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let buildingUseLabel: String = {
            let code = model.draft.buildingUse
            guard !code.isEmpty else { return "-" }
            let base = model.options?.buildingUses.first { $0.code == code }?.label ?? code
            if code == "ETC", !model.draft.buildingUseEtc.trimmed.isEmpty {
                return "\(base) (\(model.draft.buildingUseEtc.trimmed))"
            }
            return base
        }()
        let facilitiesSummary: String = {
            if model.draft.facilities.isEmpty { return "선택 안 함" }
            let optionLabels = Dictionary(
                (model.options?.facilities ?? []).map { ($0.code, $0.label) },
                uniquingKeysWith: { first, _ in first }
            )
            return model.draft.facilities.sorted().map { optionLabels[$0] ?? $0 }.joined(separator: " · ")
        }()
        let capacitySummary = model.draft.capacity.trimmed.isEmpty
            ? "제한 없음"
            : "\((Int(model.draft.capacity.trimmed).map(String.init)) ?? model.draft.capacity.trimmed)명"
        let equipmentSummary = model.draft.equipment.isEmpty
            ? "없음"
            : model.draft.equipment
                .map { "\($0.name.trimmed) \(Int($0.quantity.trimmed).map(String.init) ?? $0.quantity.trimmed)개" }
                .joined(separator: " · ")
        let priceSummary = "\(ExploreFormat.won(Int(model.draft.dailyPrice) ?? 0))/일 · 이용 가능 날짜 \(model.draft.dates.count)일"

        return VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("제출 내용을\n확인해 주세요")
                    .dsTypography(DsType.display)
                    .foregroundStyle(DsColor.text)
                Text("검수를 통과하면 탐색 목록과 지도에 공개돼요.")
                    .dsTypography(DsType.body)
                    .foregroundStyle(DsColor.textSub)
            }

            VStack(alignment: .leading, spacing: 14) {
                summaryRow("공간 기본 정보", "\(model.draft.name) · \(model.draft.area)㎡")
                summaryRow("위치", fullAddress)
                summaryRow("건축물 용도", buildingUseLabel)
                summaryRow("보유 시설 (선택)", facilitiesSummary)
                summaryRow("최대 수용 인원", capacitySummary)
                summaryRow("빌려주는 비품", equipmentSummary)
                summaryRow("가격 협의", model.draft.negotiable ? "협의 가능" : "정가로만 신청")
                summaryRow("기본 요금 · 일정", priceSummary)
                if let saved = model.space {
                    summaryRow(
                        "저장된 첨부 자료",
                        "제공 권한 증빙 \(saved.proofs.count)건 · 현장 사진 \(model.draft.existingPhotoIDs.count)장"
                    )
                }
                summaryRow(
                    "추가할 첨부 자료",
                    "제공 권한 증빙 \(model.draft.proof != nil ? 1 : 0)건 · 현장 사진 \(model.draft.photos.count)장 · 업로드 전"
                )
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))

            Text("공간 정보를 저장한 뒤 사진·증빙을 차례로 업로드해요. 관리자가 검수 상태를 결정해요.")
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)

            VStack(alignment: .leading, spacing: 8) {
                Text("단계별 수정")
                    .dsTypography(DsType.labelBold)
                    .foregroundStyle(DsColor.text)
                DsFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(0..<4, id: \.self) { index in
                        DsCompactButton(titles[index], style: .secondary) {
                            model.error = nil
                            model.workspace.step = index
                        }
                    }
                }
            }
        }
    }

    private func summaryRow(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .dsTypography(DsType.caption)
                .foregroundStyle(DsColor.textSub)
            Text(value)
                .dsTypography(DsType.bodyMedium)
                .foregroundStyle(DsColor.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var reconcile: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("제출 결과를\n확인해 주세요")
                .dsTypography(DsType.display)
                .foregroundStyle(DsColor.text)

            DsInfoNote("서버 응답을 받지 못했어요. 내 공간의 등록·첨부 내역을 확인한 뒤 반영 여부를 선택해 주세요.")

            if let space = model.space {
                VStack(alignment: .leading, spacing: 12) {
                    DsKeyValueRow(
                        label: space.title ?? "공간",
                        value: "사진 \(space.photos.count)장 · 증빙 \(space.proofs.count)건"
                    )
                    ProviderSpacePhotoStrip(photos: space.photos)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))
            }

            if model.draft.pendingWrite == .create {
                let candidates = model.workspace.spaces.filter { $0.title?.trimmed == model.draft.name.trimmed }
                VStack(alignment: .leading, spacing: 12) {
                    DsKeyValueRow(label: model.draft.name, value: model.draft.address)
                    DsDivider()
                    Text("등록된 공간 선택")
                        .dsTypography(DsType.labelBold)
                        .foregroundStyle(DsColor.text)
                    if candidates.isEmpty {
                        Text("일치하는 공간이 아직 보이지 않으면 아래 '내 공간에서 다시 확인'을 눌러 주세요.")
                            .dsTypography(DsType.caption)
                            .foregroundStyle(DsColor.textSub)
                    } else {
                        DsFlowLayout(horizontalSpacing: 8, verticalSpacing: 8) {
                            ForEach(candidates, id: \.id) { space in
                                let selected = createdID == space.id
                                DsChip(space.title ?? "이름 없는 공간", selected: selected) {
                                    createdID = selected ? nil : space.id
                                }
                            }
                        }
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DsColor.surface, in: RoundedRectangle(cornerRadius: DsRadius.card))
            }

            if let error = model.error {
                Text(error)
                    .dsTypography(DsType.captionMedium)
                    .foregroundStyle(DsColor.danger)
            }

            VStack(spacing: 8) {
                DsButton("내 공간에서 다시 확인", style: .secondary, enabled: !busy) {
                    Task {
                        await model.workspace.load()
                        if let id = model.draft.spaceID {
                            do { model.space = try await model.workspace.api.send(Endpoints.providerSpace(spaceId: id)) }
                            catch { model.error = ProviderRules.message(error) }
                        }
                    }
                }
                DsPrimaryButton(
                    "반영됐어요",
                    enabled: !busy && !(model.draft.pendingWrite == .create && createdID == nil),
                    loading: model.workspace.submitting
                ) {
                    Task { await model.resolve(applied: true, createdID: createdID) }
                }
                DsButton("반영되지 않았어요", style: .ghost, enabled: !busy) {
                    Task { await model.resolve(applied: false) }
                }
            }
        }
    }

    @ViewBuilder private var optionsStatus: some View {
        if let error = model.optionsError {
            VStack(alignment: .leading, spacing: 8) {
                Text(error)
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.danger)
                DsCompactButton("선택 항목 다시 불러오기") { optionsRetry += 1 }
            }
        } else if model.options == nil {
            HStack(spacing: 8) {
                DsSpinner(size: 16, color: DsColor.point)
                Text("선택 항목을 불러오는 중")
                    .dsTypography(DsType.caption)
                    .foregroundStyle(DsColor.textSub)
            }
        }
    }

    private func mergedSingleOptions(_ values: [OptionItemDTO], current: String) -> [OptionItemDTO] {
        guard !current.isEmpty, !values.contains(where: { $0.code == current }) else { return values }
        return values + [OptionItemDTO(code: current, label: current)]
    }

    private func mergedOptions(_ values: [OptionItemDTO], selected: Set<String>) -> [OptionItemDTO] {
        let known = Set(values.map(\.code))
        return values + selected.subtracting(known).sorted().map { OptionItemDTO(code: $0, label: $0) }
    }

    private func draftBinding<T>(_ key: WritableKeyPath<ProviderDraft, T>) -> Binding<T> {
        Binding { model.draft[keyPath: key] } set: { model.draft[keyPath: key] = $0 }
    }

    private enum Input { case text, digits, decimal }

    private func bounded(_ key: WritableKeyPath<ProviderDraft, String>, limit: Int, keyboard: Input = .text, hint: String? = nil) -> Binding<String> {
        Binding { model.draft[keyPath: key] } set: { value in
            let valid: Bool
            switch keyboard {
            case .text: valid = true
            case .digits: valid = ProviderRules.matches(value, "[0-9]*")
            case .decimal: valid = ProviderRules.matches(value, #"[0-9]*(\.[0-9]*)?"#)
            }
            guard value.utf16.count <= limit, valid else {
                model.error = hint ?? (keyboard == .text ? "입력할 수 있는 길이를 넘었어요" : "숫자는 \(limit)자리까지 입력할 수 있어요")
                return
            }
            model.draft[keyPath: key] = value
            model.error = nil
        }
    }

    private func equipment(_ id: UUID, _ key: WritableKeyPath<ProviderDraft.Equipment, String>, limit: Int, digits: Bool = false) -> Binding<String> {
        Binding { model.draft.equipment.first { $0.id == id }?[keyPath: key] ?? "" } set: { value in
            guard value.utf16.count <= limit, !digits || ProviderRules.matches(value, "[0-9]*") else {
                model.error = digits ? "비품 수량은 1~999개, 숫자로 입력해 주세요" : "비품 이름은 40자까지 쓸 수 있어요"
                return
            }
            if let index = model.draft.equipment.firstIndex(where: { $0.id == id }) {
                model.draft.equipment[index][keyPath: key] = value
                model.error = nil
            }
        }
    }

    private func advance() {
        guard !busy else { return }
        if step == 4 {
            Task { await model.submit() }
        } else if step == 0, model.draft.basicError() == nil,
                  model.draft.stepError(0) != nil, !model.manualCoordinates {
            locate(advance: true)
        } else { model.next() }
    }

    private func locate(advance: Bool) {
        geocoding = Task { await model.geocode(advance: advance) }
    }

    private func importProof(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize
            guard size.map({ $0 <= 20 * 1024 * 1024 }) == true else { throw APIError.fileTooLarge }
            try model.setProof(name: url.lastPathComponent, bytes: Data(contentsOf: url))
            model.error = nil
        } catch { model.error = ProviderRules.message(error) }
    }

    private func loadPhotos(_ items: [PhotosPickerItem]) {
        importingPhotos = true
        Task {
            defer { importingPhotos = false; pickedPhotos = [] }
            do {
                var photos: [Data] = []
                for item in items {
                    guard let data = try await item.loadTransferable(type: Data.self) else {
                        throw ExploreFailure("사진을 다시 선택해 주세요")
                    }
                    photos.append(data)
                }
                try model.addPhotos(photos)
                model.error = nil
            } catch { model.error = ProviderRules.message(error) }
        }
    }
}
