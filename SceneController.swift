import HotwireNative
import SafariServices
import UIKit
import WebKit

final class SceneController: UIResponder {
    var window: UIWindow?

    private let rootURL = Demo.current
    private lazy var tabBarController = HotwireTabBarController(navigatorDelegate: self)

    // Evita prompts duplicados/concurrentes de 401
    private var isPromptingAuth = false

    // MARK: - Authentication
    private func promptForAuthentication() {
        guard !isPromptingAuth else { return }
        isPromptingAuth = true

        DispatchQueue.main.async {
            // Limpia posible estado anterior
            self.tabBarController.activeNavigator.pop(animated: false)

            // Oculta tabs mientras se muestra el login
            self.tabBarController.tabBar.isHidden = true

            // Importante: sin "/" inicial
            let authURL = self.rootURL.appendingPathComponent("session/new")
            self.tabBarController.activeNavigator.route(authURL)

            // Pequeño debounce por si llegan varias 401 seguidas
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                self.isPromptingAuth = false
            }
        }
    }
}

// MARK: - UIWindowSceneDelegate
extension SceneController: UIWindowSceneDelegate {
    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }

        window = UIWindow(windowScene: windowScene)
        window?.rootViewController = tabBarController
        window?.makeKeyAndVisible()

        tabBarController.load(HotwireTab.all)

        // Si querés ocultarlas desde el arranque, descomenta:
        // tabBarController.tabBar.isHidden = true
    }
}

// MARK: - NavigatorDelegate
extension SceneController: NavigatorDelegate {
    func handle(proposal: VisitProposal, from navigator: Navigator) -> ProposalResult {
        switch proposal.viewController {
        case NumbersViewController.pathConfigurationIdentifier:
            return .acceptCustom(
                NumbersViewController(
                    url: proposal.url,
                    navigator: navigator
                )
            )
        case RefreshAppViewController.pathConfigurationIdentifier:
            // Usuario autenticado: vuelve a cargar tabs y muéstralas
            tabBarController.load(HotwireTab.all)
            tabBarController.tabBar.isHidden = true
            return .accept
        case RefreshAppLogoutViewController.pathConfigurationIdentifier:
            // Usuario autenticado: vuelve a cargar tabs y muéstralas
//            tabBarController.load(HotwireTab.all)
            tabBarController.tabBar.isHidden = true
            return .accept
        default:
            return .accept
        }
    }

    func visitableDidFailRequest(
        _ visitable: any Visitable,
        error: any Error,
        retryHandler: RetryBlock?
    ) {
        if let turboError = error as? TurboError,
           case let .http(statusCode) = turboError,
           statusCode == 401 {
            promptForAuthentication()
        } else if let errorPresenter = visitable as? ErrorPresenter {
            errorPresenter.presentError(error) {
                retryHandler?()
            }
        } else {
            let alert = UIAlertController(
                title: "Visit failed!",
                message: error.localizedDescription,
                preferredStyle: .alert
            )
            alert.addAction(UIAlertAction(title: "OK", style: .default))
            tabBarController.activeNavigator.present(alert, animated: true)
        }
    }
}
