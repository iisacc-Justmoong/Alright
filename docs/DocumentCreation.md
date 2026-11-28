# Alright 문서 생성

2026-09-25 · 버전 0.6.1 · Swift 6 · macOS 전용

**우클릭 → Alright → 파일 생성 → Finder에서 제목 입력**으로 사용한다. 생성 후 기본 앱이나 Adobe 앱을 실행하지 않는다. 접근성 권한이 있으면 직접 배포판은 Finder 이름 편집을 시작한다. 그렇지 않거나 App Store 모드이면 생성 파일을 선택하고 사용자가 Return으로 편집한다. 같은 이름이 존재하면 초기 파일명에 ` 2`, ` 3`을 붙이며 기존 파일을 덮어쓰지 않는다.

- 메뉴: 새 텍스트; 형식: `.txt`; 초기 문서: 0바이트
- 메뉴: 새로운 마크다운; 형식: `.md`; 초기 문서: 0바이트
- 메뉴: 새 서식 있는 텍스트; 형식: `.rtf`; 초기 문서: 빈 서식 문서
- 메뉴: 신규 PDF; 형식: `.pdf`; 초기 문서: A4 세로 빈 페이지 1개
- 메뉴: 새 Word 문서; 형식: `.docx`; 초기 문서: A4 세로 빈 본문
- 메뉴: 새 Excel 통합 문서; 형식: `.xlsx`; 초기 문서: 빈 Sheet1, A1 선택
- 메뉴: 신규 PowerPoint 프레젠테이션; 형식: `.pptx`; 초기 문서: 16:9 빈 슬라이드 1개
- 메뉴: 신규 OpenDocument 텍스트; 형식: `.odt`; 초기 문서: A4 세로 빈 본문
- 메뉴: 신규 OpenDocument 스프레드시트; 형식: `.ods`; 초기 문서: 빈 Sheet1
- 메뉴: 신규 OpenDocument 프레젠테이션; 형식: `.odp`; 초기 문서: 16:9 빈 슬라이드 1개
- 메뉴: 신규 JSON; 형식: `.json`; 초기 문서: 빈 객체 `{}`와 개행
- 메뉴: 신규 CSV; 형식: `.csv`; 초기 문서: 빈 CSV, 0바이트
- 메뉴: 신규 HTML; 형식: `.html`; 초기 문서: UTF-8·뷰포트 메타데이터와 빈 body
- 메뉴: 신규 SVG; 형식: `.svg`; 초기 문서: 1920×1080 빈 SVG 캔버스
- 메뉴: New Photoshop Document; 형식: `.psd`; 초기 문서: 우클릭한 화면 크기, RGB 8비트, 72ppi, 투명 Layer 1
- 메뉴: New Illustrator Document; 형식: `.ai`; 초기 문서: 우클릭한 화면 크기, RGB, 아트보드 1개, 빈 Layer 1

## 메뉴 아이콘

Alright 그룹과 문서 16종은 SF Symbols를 사용한다. 메뉴가 요청될 때 현재 모양의 `NSColor.labelColor`로 단색 이미지를 만들고 템플릿 속성도 유지한다. macOS 27의 Finder에서 원본 SF Symbol과 `isTemplate`만 전달하면 검은색으로 표시되므로, 프로세스 간 전달 과정에서 템플릿 정보가 적용되지 않아도 글자 계열 색상이 유지되도록 픽셀에 반영한다. 색상을 고정된 흰색으로 지정하거나 이전 메뉴의 이미지를 캐시하지 않는다. Finder가 템플릿을 적용하지 않는 경우 선택 강조 시에도 메뉴를 열 때 계산한 아이콘 색상이 유지된다.

SVG·Illustrator는 실제 지원되는 `point.topleft.down.to.point.bottomright.curvepath`를 사용한다. 존재하지 않는 `bezier.path`에 의한 Finder 기본 `+` 아이콘을 제거했다. FinderMenu 테스트는 그룹·16종 아이콘과 밝은 모드·어두운 모드·각 고대비 모드에서 TIFF 전달 후의 실제 픽셀 색상·비어 있지 않은 심볼을 검증한다. 실제 Finder 메뉴 확인 자료는 `resources/.recovery/build-history-20261030/verification/menu-icons/`에 보관한다.

## 화면 크기

Finder 메뉴를 구성하는 순간 포인터가 속한 NSScreen의 전체 frame × backingScaleFactor를 정수 픽셀로 저장한다. Dock·메뉴 막대를 뺀 작업 영역이 아니라 전체 화면 기준이다. 다중 모니터에서는 우클릭한 화면을 사용하며, 요청 처리 중 포인터를 다른 화면으로 옮겨도 캡처한 크기를 유지한다. Retina·화면 회전·비정형 너비를 지원한다. PSD와 AI에는 같은 크기가 기록된다. 표시 장치가 없는 예외 환경만 1920×1080을 사용한다. 각 축 1–16383 픽셀을 허용하며 범위 밖 크기를 조용히 축소하지 않고 오류로 처리한다.

## 문서 형식

Office 6종은 [Office 문서 생성](OfficeDocuments.md)에 원본 XML 구조·빌드 패키징·검증 절차를 기록한다. Microsoft Office와 OpenDocument 항목 사이에 구분선을 두며 기존과 같은 Alright 하위 메뉴에서 바로 선택한다.

PSD는 `PhotoshopDocument.swift`가 [Adobe Photoshop 파일 형식 명세](https://www.adobe.com/devnet-apps/photoshop/fileformatashtml/)에 따라 매번 생성한다. PSD 버전 1의 레이어·RGBA 채널·PackBits 압축·72ppi 리소스를 포함한다. 폭이 128의 배수가 아니어도 마지막 run을 올바르게 기록한다.

AI는 Illustrator 2026에서 저장한 **압축하지 않은 Illustrator 2020 호환·PDF 호환·ICC 프로필 포함** 빈 문서의 편집 스트림을 사용한다. `IllustratorDocument.swift`가 native artboard 좌표와 cropmarks를 새 크기로 변경하고, 동일한 크기의 PDF 페이지와 올바른 xref·스트림 길이를 작성한다. 일반 PDF를 AI로 이름만 바꾸는 방식이 아니다. Adobe 실행이나 Apple Events 자동화 없이 생성한다.

원본 템플릿을 갱신할 때는 Illustrator에서 빈 RGB 1920×1080 문서를 위 설정으로 저장한 뒤 실행한다.

```sh
python3 tools/ExtractIllustratorTemplate.py build/blank-uncompressed.ai resources/DocumentTemplates
cmake --build build
ctest --test-dir build --output-on-failure
```

`Blank.aiprivate`와 `Blank.aimetadata`가 실행 시 사용하는 리소스이다. 과거 고정 크기 `Blank.ai`, `Blank.psd`, `GeneratePSDTemplate.swift`는 0.4.0의 원본 기록이며 현재 생성 경로에서는 사용하지 않는다.

## 권한과 처리 흐름

Finder 확장은 App Sandbox를 유지하고 시스템 루트와 마운트된 볼륨을 감시한다. 직접 배포 백그라운드 서비스는 운영체제가 허용한 위치에 생성한다. App Store 서비스는 저장된 북마크를 재사용하거나 대상 또는 상위 폴더를 선택받는다. 직접 배포판에서 접근성 권한이 있으면 Finder 이름 편집을 자동으로 시작하고, 권한이 없거나 App Store 모드이면 파일을 선택해 수동 편집을 지원한다. 저장된 폴더의 device/inode와 운영체제 접근 제한은 유지한다. 상세 계약은 [Finder 전역 메뉴](GlobalFinderMenu.md)와 [백그라운드 실행](BackgroundOperation.md)을 참조한다.

- `FolderStore.swift`: 버전 4 전역 요청으로 문서 종류·화면 크기·대상 경로를 전달한다. 버전 1–3 요청 호환, 만료·중복·잘못된 경로와 크기 거부를 유지한다.
- `FinderSync.swift`: 루트와 마운트된 볼륨을 감시하고 연결·분리 시 갱신한다. 메뉴의 경로·종류·화면 크기를 tag로 보존하고 일회성 요청을 XPC로 서비스에 전달한다.
- `DocumentCreator.swift`: 숨김 임시 파일에 전체 내용을 기록·fsync 후 `renameatx_np(RENAME_EXCL)`로 게시한다. 오류 시 임시 파일을 정리한다.
- `DocumentService.swift`: 직접 배포판은 대상 경로에 생성하고 샌드박스 배포판은 기존 또는 새 폴더 권한을 검증한다. 이전 요청은 기존 등록 폴더 ID를 검사한다.
- `FinderRenamer.swift`: Finder에 파일을 표시한 뒤 **실제로 단일 선택된 파일 URL이 생성 파일과 일치하는지** 확인한다. Finder의 Rename 메뉴를 접근성 API로 누른 뒤 이름 편집 포커스를 확인하고 종료한다. 무조건적인 Return 키 입력·편집기 열기는 없다. 다른 선택을 감지하면 이름 변경 명령을 실행하지 않는다.
- `DocumentWorker.swift`: 설정 앱과 독립된 사용자 세션에서 요청을 직렬 처리하고 샌드박스 권한이 없으면 macOS 폴더 선택창을 표시한다.

권한 선택을 취소하거나 다른 위치를 선택하면 파일 생성 전에 중단한다. macOS 또는 파일 시스템이 쓰기를 거부하면 오류를 표시한다. 파일 생성 후 Finder 응답에 실패하면 파일은 보존하고 오류를 표시한다.

## 검증

CTest 14개가 TXT 충돌·동시 생성·경로 이탈, 16종 생성, Office 문서 구조, PSD·AI 크기, 전역 및 기존 요청, 메뉴와 볼륨 목록, 권한 재사용·취소, 서비스 요청 직렬화, 터미널 연동, 로그인 설정과 SwiftUI 연결, 단일 앱·서명을 검증한다. 실제 Finder 노출, 서비스 시작과 샌드박스 선택창은 이번에 실행 검증하지 않았다. 과거 검증 자료는 `resources/.recovery/build-history-20261030/verification/`에 보관한다.
