//
//  Request+ImageDetails.swift
//  Rewind
//
//  Created by Aleksei Sherstnev on 1. 1. 2027.
//

import Foundation

extension Network.Request {
  static func translate(params: TranslateParams) -> Network.Request<String> {
    Network.translate(params: params)
  }
}

extension Network {
  // https://docs.cloud.google.com/translate/docs/reference/rest/v2/translate
  fileprivate static func translate(params: TranslateParams) -> Request<String> {
    struct Response: Decodable {
      struct Data: Decodable {
        struct Translation: Decodable {
          let translatedText: String
          let model: String?
          let detectedSourceLanguage: String?
        }

        let translations: [Translation]
      }

      let data: Data
    }

    return Request(
      makeURLRequest: {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "translation.googleapis.com"
        components.path = "/language/translate/v2"
        components.queryItems = [
          URLQueryItem(name: "key", value: Secrets.googleApiKey),
        ]

        var request = URLRequest(url: components.url!)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        let body: [String: Any] = [
          "q": params.text,
          "target": params.target,
          "format": "text",
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
      },
      parseResult: { data in
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard let translation = response.data.translations.first else {
          throw HandlingError("No translations found")
        }
        return translation.translatedText
      },
    )
  }
}
