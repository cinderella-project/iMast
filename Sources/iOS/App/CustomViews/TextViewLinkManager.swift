//
//  TextViewLinkManager.swift
//
//  iMast https://github.com/cinderella-project/iMast
//
//  Created by user on 2026/12/29.
//
//  ------------------------------------------------------------------------
//
//  Copyright 2017-2021 rinsuki and other contributors.
// 
//  Licensed under the Apache License, Version 2.0 (the "License");
//  you may not use this file except in compliance with the License.
//  You may obtain a copy of the License at
// 
//      http://www.apache.org/licenses/LICENSE-2.0
// 
//  Unless required by applicable law or agreed to in writing, software
//  distributed under the License is distributed on an "AS IS" BASIS,
//  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and
//  limitations under the License.

import UIKit
import iMastiOSCore
import Mew

class TextViewLinkManager: NSObject, UITextViewDelegate {
    enum Action {
        case user(MastodonID)
        case media(URL)
        case post(MastodonID)
        case hashtag(String)
    }
    
    struct AutoResolveType: OptionSet {
        let rawValue: Int
        
        static let hashtag = AutoResolveType(rawValue: 1)
        static let mention = AutoResolveType(rawValue: 2)
    }
    
    weak var viewController: (any UIViewController & Instantiatable)?
    var links: [URL: Action] = [:]
    var autoResolveType: AutoResolveType = []
    
    init(viewController: any UIViewController & Instantiatable) {
        self.viewController = viewController
    }
    
    func setLinks(from post: MastodonPostContentProtocol) {
        links = [:]
        if let post = post as? MastodonPost {
            for mention in post.mentions {
                if let url = URL(string: mention.url) {
                    links[url] = .user(mention.id)
                }
            }
        }
        for media in post.attachments {
            if let urlString = media.textUrl, let url = URL(string: urlString), let destURL = URL(string: media.url) {
                links[url] = .media(destURL)
            }
        }
        autoResolveType = [.hashtag]
    }
    
    func setLinks(from announcement: MastodonAnnouncement) {
        links = [:]
        for mention in announcement.mentions {
            links[mention.url] = .user(mention.id)
        }
        for status in announcement.statuses {
            links[status.url] = .post(status.id)
        }
        for tag in announcement.tags {
            links[tag.url] = .hashtag(tag.name)
        }
        autoResolveType = []
    }
    
    func setLinksForUserProfile() {
        links = [:]
        autoResolveType = [.mention, .hashtag]
    }
    
    func textView(_ textView: UITextView, shouldInteractWith url: URL, in characterRange: NSRange, interaction: UITextItemInteraction) -> Bool {
        switch interaction {
        case .invokeDefaultAction:
            guard let viewController, let userToken = viewController.environment as? MastodonUserToken else {
                return true
            }
            var url = url
            let visibleString = (textView.attributedText.string as NSString).substring(with: characterRange)
            if let action = links[url] {
                switch action {
                case .user(let userID):
                    Task {
                        do {
                            let user = try await MastodonEndpoint.GetAccount(target: userID).request(with: userToken)
                            let newVC = UserProfileTopViewController(with: user, environment: userToken)
                            viewController.navigationController?.pushViewController(newVC, animated: true)
                        } catch {
                            viewController.errorReport(error: error)
                        }
                    }
                    return false
                case .post(let postID):
                    Task {
                        do {
                            let post = try await MastodonEndpoint.GetPost(postOrID: .id(postID)).request(with: userToken)
                            let newVC = MastodonPostDetailViewController(with: post, environment: userToken)
                            viewController.navigationController?.pushViewController(newVC, animated: true)
                        } catch {
                            viewController.errorReport(error: error)
                        }
                    }
                    return false
                case .media(let newURL):
                    url = newURL
                case .hashtag(let tag):
                    let newVC = HashtagTimelineViewController(hashtag: tag, environment: userToken)
                    viewController.navigationController?.pushViewController(newVC, animated: true)
                    return false
                }
            }
            if autoResolveType.contains(.hashtag), visibleString.starts(with: "#") {
                let tag = String(visibleString[visibleString.index(after: visibleString.startIndex)...])
                let newVC = HashtagTimelineViewController(hashtag: tag, environment: userToken)
                viewController.navigationController?.pushViewController(newVC, animated: true)
                return false
            }
            if autoResolveType.contains(.mention), visibleString.hasPrefix("@") {
                viewController.resolveUserProfile(userToken: userToken, url: url)
                return false
            }
            viewController.open(url: url, role: .links)
            return false
        case .presentActions:
            return true // TODO: メニュー項目に追加できないか検討
        case .preview:
            return false // TODO: 独自プレビュー実装できないか検討
        @unknown default:
            return true
        }
    }
    
    @available(iOS 17.0, *)
    func textView(_ textView: UITextView, menuConfigurationFor textItem: UITextItem, defaultMenu: UIMenu) -> UITextItem.MenuConfiguration? {
        guard
            case .link(let url) = textItem.content,
            let scheme = url.scheme?.lowercased(),
            scheme == "http" || scheme == "https",
            let viewController,
            let userToken = viewController.environment as? MastodonUserToken
        else {
            return .init(menu: defaultMenu)
        }
        
        let lookupAction = UIAction(title: L10n.Localizable.lookupUrl, image: UIImage(systemName: "magnifyingglass")) { _ in
            let vc = SearchViewController(with: url.absoluteString, environment: userToken)
            viewController.navigationController?.pushViewController(vc, animated: true)
        }
        
        return .init(menu: defaultMenu.replacingChildren(defaultMenu.children + [lookupAction]))
    }
}
