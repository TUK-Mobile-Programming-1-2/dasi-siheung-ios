import Foundation

struct CommentRequest: Codable, Sendable {
    var content: String
}

struct PostRequest: Codable, Equatable, Sendable {
    var category: String
    var title: String
    var content: String
}

struct AuthorDTO: Codable, Sendable {
    var id: Int64 = 0
    var name: String = ""
    var role: String = "USER"
}

extension AuthorDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(Int64.self, forKey: .id) ?? 0
        name = try values.decodeIfPresent(String.self, forKey: .name) ?? ""
        role = try values.decodeIfPresent(String.self, forKey: .role) ?? "USER"
    }
}

struct CommentDTO: Codable, Sendable {
    var id: Int64
    var postId: Int64 = 0
    var author: AuthorDTO?
    var content: String = ""
    var createdAt: String?
    var editedAt: String?
}

extension CommentDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        postId = try values.decodeIfPresent(Int64.self, forKey: .postId) ?? 0
        author = try values.decodeIfPresent(AuthorDTO.self, forKey: .author)
        content = try values.decodeIfPresent(String.self, forKey: .content) ?? ""
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
        editedAt = try values.decodeIfPresent(String.self, forKey: .editedAt)
    }
}

struct PostDetailDTO: Codable, Sendable {
    var id: Int64
    var category: String = "QUESTION"
    var title: String = ""
    var content: String = ""
    var author: AuthorDTO?
    var commentCount: Int = 0
    var viewCount: Int = 0
    var mine: Bool = false
    var createdAt: String?
    var updatedAt: String?
    var photos: [PostPhotoDTO] = []
}

extension PostDetailDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        category = try values.decodeIfPresent(String.self, forKey: .category) ?? "QUESTION"
        title = try values.decodeIfPresent(String.self, forKey: .title) ?? ""
        content = try values.decodeIfPresent(String.self, forKey: .content) ?? ""
        author = try values.decodeIfPresent(AuthorDTO.self, forKey: .author)
        commentCount = try values.decodeIfPresent(Int.self, forKey: .commentCount) ?? 0
        viewCount = try values.decodeIfPresent(Int.self, forKey: .viewCount) ?? 0
        mine = try values.decodeIfPresent(Bool.self, forKey: .mine) ?? false
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
        updatedAt = try values.decodeIfPresent(String.self, forKey: .updatedAt)
        photos = try values.decodeIfPresent([PostPhotoDTO].self, forKey: .photos) ?? []
    }
}

struct PostPhotoDTO: Codable, Sendable {
    var id: Int64 = 0
    var url: String = ""
}

extension PostPhotoDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decodeIfPresent(Int64.self, forKey: .id) ?? 0
        url = try values.decodeIfPresent(String.self, forKey: .url) ?? ""
    }
}

struct PostSummaryDTO: Codable, Sendable {
    var id: Int64
    var category: String = "QUESTION"
    var title: String = ""
    var author: AuthorDTO?
    var commentCount: Int = 0
    var viewCount: Int = 0
    var createdAt: String?
    var thumbnailUrl: String?
    var contentPreview: String?
}

extension PostSummaryDTO {
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(Int64.self, forKey: .id)
        category = try values.decodeIfPresent(String.self, forKey: .category) ?? "QUESTION"
        title = try values.decodeIfPresent(String.self, forKey: .title) ?? ""
        author = try values.decodeIfPresent(AuthorDTO.self, forKey: .author)
        commentCount = try values.decodeIfPresent(Int.self, forKey: .commentCount) ?? 0
        viewCount = try values.decodeIfPresent(Int.self, forKey: .viewCount) ?? 0
        createdAt = try values.decodeIfPresent(String.self, forKey: .createdAt)
        thumbnailUrl = try values.decodeIfPresent(String.self, forKey: .thumbnailUrl)
        contentPreview = try values.decodeIfPresent(String.self, forKey: .contentPreview)
    }
}
