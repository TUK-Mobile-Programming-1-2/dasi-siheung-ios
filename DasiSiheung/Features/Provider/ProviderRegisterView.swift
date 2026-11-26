import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ProviderRegisterView: View {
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

    init(model: ProviderModel) {
        _model = State(initialValue: ProviderRegistrationModel(workspace: model))
    }

    private let titles = ["기본 정보", "시설·활동", "일정·요금", "첨부", "확인"]
    private var step: Int { model.workspace.step }
    private var busy: Bool { model.workspace.submitting || model.locating || importingPhotos }
    private var maxDay: Date { ExploreDate.adding(365, to: ExploreDate.today) }

    var body: some View {
        Form {
            if model.ready {
                Section {
                    Text("\(step + 1)/5 · \(titles[step])").font(.headline).accessibilityAddTraits(.isHeader)
                }
                if model.draft.outcomeUnknown { reconcile }
                else {
                    switch step {
                    case 0: basics
                    case 1: choices
                    case 2: schedule
                    case 3: attachments
                    default: summary
                    }
                }
                if let error = model.error { Text(error).foregroundStyle(DsColor.danger) }
                if let progress = model.progress { ProgressView("첨부 파일 올리는 중 \(progress)") }
                else if busy { ProgressView(model.locating ? "주소에서 좌표 찾는 중" : "처리 중") }
                if !model.draft.outcomeUnknown {
                    Button(step == 4 ? "제출하기" : "다음") { advance() }
                        .disabled(busy)
                }
            } else if let error = model.startupError {
                Text(error).foregroundStyle(DsColor.danger)
                Button("다시 시도") { openRetry += 1 }
            } else if !model.confirmingReplacement { ProgressView("작성 내용을 불러오는 중") }
        }
        .environment(\.calendar, ExploreDate.calendar)
        .environment(\.timeZone, ExploreDate.calendar.timeZone)
        .navigationTitle(model.draft.spaceID == nil ? "공간 등록" : "공간 수정")
        .navigationBarTitleDisplayMode(.inline)
        .disabled(busy)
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
                } label: { Label("뒤로", systemImage: "chevron.backward") }
                .disabled(model.workspace.submitting || importingPhotos)
            }
            if model.ready {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("나가기") { leave = true }.disabled(busy)
                }
            }
        }
        .confirmationDialog(leaveTitle, isPresented: $leave, titleVisibility: .visible) {
            Button("기기에 저장하고 나가기") { geocoding?.cancel(); model.saveAndExit() }
            Button("계속 작성", role: .cancel) {}
        }
        .confirmationDialog("저장한 작성 내용이 있어요. 선택한 공간으로 바꿀까요?",
                            isPresented: $model.confirmingReplacement, titleVisibility: .visible) {
            Button("작성 내용 교체", role: .destructive) { Task { await model.open(replace: true) } }
            Button("취소", role: .cancel) { model.workspace.back() }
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

    private var leaveTitle: String {
        if model.draft.outcomeUnknown { return "요청 결과를 확인하지 못했어요. 내 공간에서 등록·첨부 내역을 확인해 주세요" }
        if model.draft.spaceID != nil { return "이미 저장된 내용은 그대로예요. 나머지는 공간 수정에서 이어서 할 수 있어요" }
        return "작성 내용을 이 기기에 저장할까요?"
    }

    private var basics: some View {
        Group {
            Section("공간 정보") {
                TextField("공간명", text: bounded(\.name, limit: 60))
                TextField("공간 소개", text: bounded(\.description, limit: 2000), axis: .vertical).lineLimit(3...8)
                TextField("도로명 주소", text: bounded(\.address, limit: 200)).onChange(of: model.draft.address) {
                    model.draft.latitude = ""
                    model.draft.longitude = ""
                }
                TextField("건물 이름 (선택)", text: bounded(\.buildingName, limit: 60))
                TextField("호실 (선택)", text: bounded(\.unitNumber, limit: 30))
                Button("주소에서 좌표 찾기") { locate(advance: false) }
                DisclosureGroup("좌표 직접 입력", isExpanded: $model.manualCoordinates) {
                    TextField("위도", text: bounded(\.latitude, limit: 25)).keyboardType(.numbersAndPunctuation)
                    TextField("경도", text: bounded(\.longitude, limit: 25)).keyboardType(.numbersAndPunctuation)
                }
            }
            Section("건물 정보") {
                TextField("전용 면적 (㎡)", text: bounded(\.area, limit: 10, keyboard: .decimal)).keyboardType(.decimalPad)
                TextField("최대 수용 인원 (선택)", text: bounded(\.capacity, limit: 3, keyboard: .digits, hint: "최대 수용 인원은 1~500명, 숫자로 입력해 주세요"))
                    .keyboardType(.numberPad)
                optionPicker("건축물 용도", key: \.buildingUse, options: model.options?.buildingUses ?? [])
                if model.draft.buildingUse == "ETC" {
                    TextField("기타 건축물 용도", text: bounded(\.buildingUseEtc, limit: 50, hint: "기타 건축물 용도는 50자까지 쓸 수 있어요"))
                }
                optionPicker("상권 테마 (선택)", key: \.theme, options: model.options?.commercialThemes ?? [])
                optionsStatus
            }
        }
    }

    private var choices: some View {
        Group {
            Section("보유 시설") {
                toggles(model.options?.facilities ?? [], key: \.facilities)
                optionsStatus
            }
            Section("허용 활동") { toggles(model.options?.activityTypes ?? [], key: \.activities) }
            Section("비품") {
                ForEach(model.draft.equipment) { row in
                    HStack {
                        TextField("비품 이름", text: equipment(row.id, \.name, limit: 40))
                        TextField("수량", text: equipment(row.id, \.quantity, limit: 3, digits: true))
                            .keyboardType(.numberPad).frame(width: 58)
                        Button(role: .destructive) {
                            model.draft.equipment.removeAll { $0.id == row.id }
                        } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless).accessibilityLabel("비품 삭제")
                    }
                }
                Button("비품 추가") {
                    if model.draft.equipment.count < 20 { model.draft.equipment.append(.init()) }
                    else { model.error = "비품은 20줄까지 적을 수 있어요" }
                }
            }
        }
    }

    private var schedule: some View {
        Group {
            Section("이용 가능 날짜") {
                DatePicker("시작일", selection: $startDate, in: ExploreDate.today...maxDay, displayedComponents: .date)
                    .onChange(of: startDate) { if endDate < startDate { endDate = startDate } }
                DatePicker("종료일", selection: $endDate, in: ExploreDate.today...maxDay, displayedComponents: .date)
                Button("선택한 기간으로 교체") {
                    if startDate > endDate { model.error = "종료일은 시작일 이후로 선택해 주세요"; return }
                    let days = ProviderRules.dates(from: startDate, through: endDate)
                    guard days.count <= 366 else { model.error = "이용 가능 날짜는 366일까지 고를 수 있어요"; return }
                    model.draft.dates = days
                    model.error = nil
                }
                if !model.draft.dates.isEmpty { Button("날짜 비우기", role: .destructive) { model.draft.dates = [] } }
                ForEach(ProviderRules.dateRanges(model.draft.dates), id: \.self) { Text(ProviderRules.dateLabel($0)) }
            }
            Section("요금·이용 수칙") {
                TextField("1일 기본 요금 (원)", text: bounded(\.dailyPrice, limit: 10, keyboard: .digits)).keyboardType(.numberPad)
                Toggle("가격 협의 가능", isOn: draftBinding(\.negotiable))
                TextField("이용 수칙 (선택)", text: bounded(\.rules, limit: 2000), axis: .vertical).lineLimit(3...6)
            }
        }
    }

    private var attachments: some View {
        Group {
            Section("제공 권한 증빙") {
                optionPicker("증빙 종류", key: \.proofType, options: ProviderDraft.proofChoices)
                ForEach(model.space?.proofs ?? [], id: \.id) { proof in
                    Text(ProviderDraft.proofChoices.first { $0.code == proof.proofType }?.label ?? "저장된 증빙")
                        .foregroundStyle(.secondary)
                }
                if let proof = model.draft.proof {
                    Label(proof.name, systemImage: "doc")
                    if model.attachments[proof.id] == nil { Text("파일을 다시 선택해 주세요").font(.caption) }
                    Button("선택한 증빙 삭제", role: .destructive) { model.removeProof() }
                }
                Button("파일 선택 (PDF·JPG·PNG, 20MB)") { importingProof = true }
            }
            Section("현장 사진") {
                ForEach(Array(model.draft.existingPhotoIDs.enumerated()), id: \.element) { index, id in
                    HStack {
                        let url = model.space?.photos.first(where: { $0.id == id })?.url
                        ExplorePhoto(url: ExploreFormat.media(url)).frame(width: 55, height: 45).clipped()
                        Text("저장된 사진 \(index + 1)")
                        Spacer()
                        Button { model.draft.existingPhotoIDs.swapAt(index, index - 1) } label: { Image(systemName: "arrow.up") }
                            .disabled(index == 0).accessibilityLabel("사진을 앞으로 이동")
                        Button(role: .destructive) {
                            model.draft.existingPhotoIDs.removeAll { $0 == id }
                        } label: { Image(systemName: "trash") }.accessibilityLabel("저장된 사진 삭제")
                    }.buttonStyle(.borderless)
                }
                ForEach(model.draft.photos) { photo in
                    HStack {
                        if let data = model.attachments[photo.id], let image = UIImage(data: data) {
                            Image(uiImage: image).resizable().scaledToFill().frame(width: 55, height: 45).clipped()
                        }
                        Text(model.attachments[photo.id] == nil ? "\(photo.name) · 다시 선택 필요" : photo.name)
                        Spacer()
                        Button(role: .destructive) { model.removePhoto(photo.id) } label: { Image(systemName: "trash") }
                            .buttonStyle(.borderless).accessibilityLabel("선택한 사진 삭제")
                    }
                }
                let remaining = 10 - model.draft.existingPhotoIDs.count - model.draft.photos.filter { model.attachments[$0.id] != nil }.count
                PhotosPicker(selection: $pickedPhotos, maxSelectionCount: max(remaining, 1), matching: .images, preferredItemEncoding: .current) {
                    Label("사진 선택 (최대 10장, 장당 10MB)", systemImage: "photo.on.rectangle")
                }.disabled(remaining < 1)
            }
        }
    }

    private var summary: some View {
        Group {
            Section("등록 내용 확인") {
                LabeledContent("공간명", value: model.draft.name)
                LabeledContent("도로명 주소", value: model.draft.address)
                LabeledContent("전용 면적", value: model.draft.area + "㎡")
                LabeledContent("1일 이용료", value: ExploreFormat.won(Int(model.draft.dailyPrice) ?? 0))
                LabeledContent("이용 가능 날짜", value: "\(model.draft.dates.count)일")
                LabeledContent("사진", value: "\(model.draft.photos.count + model.draft.existingPhotoIDs.count)장")
                Text(model.draft.description)
            }
            Section("수정") {
                ForEach(0..<4) { index in
                    Button(titles[index]) {
                        model.error = nil
                        model.workspace.step = index
                    }
                }
            }
        }
    }

    private var reconcile: some View {
        Section("제출 결과 확인") {
            Text("서버 응답을 받지 못했어요. 내 공간의 등록·첨부 내역을 확인한 뒤 반영 여부를 선택해 주세요.")
            if let space = model.space {
                LabeledContent(space.title ?? "공간", value: "사진 \(space.photos.count)장 · 증빙 \(space.proofs.count)건")
                ProviderSpacePhotoStrip(photos: space.photos)
            }
            if model.draft.pendingWrite == .create {
                LabeledContent(model.draft.name, value: model.draft.address)
                Picker("등록된 공간", selection: $createdID) {
                    Text("선택").tag(nil as Int64?)
                    ForEach(model.workspace.spaces.filter { $0.title?.trimmed == model.draft.name.trimmed }, id: \.id) { space in
                        Text(space.title ?? "이름 없는 공간").tag(Optional(space.id))
                    }
                }
            }
            Button("내 공간에서 다시 확인") {
                Task {
                    await model.workspace.load()
                    if let id = model.draft.spaceID {
                        do { model.space = try await model.workspace.api.send(Endpoints.providerSpace(spaceId: id)) }
                        catch { model.error = ProviderRules.message(error) }
                    }
                }
            }
            Button("반영되지 않았어요") { Task { await model.resolve(applied: false) } }
            Button("반영됐어요") { Task { await model.resolve(applied: true, createdID: createdID) } }
                .disabled(model.draft.pendingWrite == .create && createdID == nil)
        }
    }

    @ViewBuilder private var optionsStatus: some View {
        if let error = model.optionsError {
            Text(error)
            Button("선택 항목 다시 불러오기") { optionsRetry += 1 }
        } else if model.options == nil { ProgressView("선택 항목을 불러오는 중") }
    }

    private func optionPicker(_ title: String, key: WritableKeyPath<ProviderDraft, String>, options: [OptionItemDTO]) -> some View {
        let current = model.draft[keyPath: key]
        return Picker(title, selection: draftBinding(key)) {
            Text("선택").tag("")
            ForEach(options, id: \.code) { Text($0.label).tag($0.code) }
            if !current.isEmpty, !options.contains(where: { $0.code == current }) { Text(current).tag(current) }
        }
    }

    private func toggles(_ values: [OptionItemDTO], key: WritableKeyPath<ProviderDraft, Set<String>>) -> some View {
        let selected = model.draft[keyPath: key]
        let known = Set(values.map(\.code))
        let options = values + selected.subtracting(known).sorted().map { OptionItemDTO(code: $0, label: $0) }
        return ForEach(options, id: \.code) { option in
            Toggle(option.label, isOn: Binding {
                model.draft[keyPath: key].contains(option.code)
            } set: { active in
                if active { model.draft[keyPath: key].insert(option.code) }
                else { model.draft[keyPath: key].remove(option.code) }
            })
        }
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
