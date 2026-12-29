//
//  AnnouncementFromMastodonViewController.swift
//
//  iMast https://github.com/cinderella-project/iMast
//
//  Created by user on 2026/08/02.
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
import Combine
import Mew
import Ikemen
import SnapKit

class AnnouncementFromMastodonViewController: UIViewController, Instantiatable, Injectable {
    typealias Input = MastodonAnnouncement
    typealias Environment = MastodonUserToken
    
    internal var input: Input
    internal let environment: Environment
    
    private let contentView = AnnouncementFromMastodonView()
    private lazy var linkManager = TextViewLinkManager(viewController: self)
    
    required init(with input: MastodonAnnouncement, environment: MastodonUserToken) {
        self.input = input
        self.environment = environment
        super.init(nibName: nil, bundle: nil)
    }
    
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }
    
    override func loadView() {
        view = UIView()
        view.addSubview(contentView)
    }
    
    override func viewDidLoad() {
        super.viewDidLoad()
        
        contentView.contentTextView.delegate = linkManager
        contentView.markAsReadButton.addTarget(self, action: #selector(markAsRead), for: .touchUpInside)
        input(self.input)
    }
    
    var horizontalConstraint: SnapKit.Constraint?
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        
        horizontalConstraint?.deactivate()
        contentView.snp.makeConstraints { make in
            self.horizontalConstraint = make.edges.equalTo(view.superview!.readableContentGuide).constraint
        }
    }
    
    func input(_ input: Input) {
        if self.input.id != input.id {
            contentView.markAsReadButton.configuration?.showsActivityIndicator = false
        }
        self.input = input
        
        contentView.readed = input.read
        
        let host = environment.app.instance.hostName
        contentView.titleLabel.text = host
        
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        contentView.publishedAtLabel.text = formatter.string(from: input.publishedAt)
        
        contentView.contentTextView.attributedText = input.content.parseText2HTMLNew(attributes: [
            .font: UIFont.preferredFont(forTextStyle: .body),
            .foregroundColor: UIColor.label,
        ])?.emojify(asyncLoadProgressHandler: { [weak contentView] in
            contentView?.contentTextView.setNeedsDisplay()
        }, emojifyProtocol: input)
        linkManager.setLinks(from: input)
    }
    
    @objc func markAsRead() {
        let currentInput = input
        contentView.markAsReadButton.configuration?.showsActivityIndicator = true
        contentView.markAsReadButton.isEnabled = false
        Task {
            do {
                _ = try await MastodonEndpoint.AnnouncementDismiss(id: currentInput.id).request(with: environment)
                await MainActor.run {
                    environment.markAsRead(id: currentInput.id)
                    if input.id == currentInput.id {
                        contentView.markAsReadButton.configuration?.showsActivityIndicator = false
//                        contentView.readed = true
                    }
                }
            } catch {
                await MainActor.run {
                    if input.id == currentInput.id {
                        contentView.markAsReadButton.configuration?.showsActivityIndicator = false
                    }
                    self.errorReport(error: error)
                }
            }
        }
    }
}
