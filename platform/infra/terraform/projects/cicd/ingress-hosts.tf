# RFPB-216 Thread B: host-based routing for Jenkins CI/CD.
#
# kubernetes_ingress_v1, not kubernetes_manifest: networking.k8s.io/v1 is a
# built-in API with a typed provider resource (matches services/ingress.tf
# and platform/edge-routing.tf's convention).
resource "kubernetes_ingress_v1" "hosts_cicd" {
  metadata {
    name      = "hosts-cicd"
    namespace = local.namespace
    annotations = {
      "nginx.org/server-aliases"        = "~.+"
      "nginx.org/proxy-connect-timeout" = "60s"
      "nginx.org/proxy-read-timeout"    = "60s"
      "nginx.org/client-max-body-size"  = "10m"
      "nginx.org/ssl-protocols"         = "TLSv1.2 TLSv1.3"
    }
    labels = local.common_labels
  }

  spec {
    ingress_class_name = "nginx"

    rule {
      host = "cicd-${var.env}-rfpbuilder.negd.in"

      http {
        path {
          path      = "/"
          path_type = "Prefix"

          backend {
            service {
              name = "jenkins"
              port {
                number = 8080
              }
            }
          }
        }
      }
    }
  }

  # Matches main.tf's helm_release.jenkins dependency: platform-system is
  # provisionally owned here (RFPB-89, var.create_platform_system_namespace)
  # until the platform project is bootstrapped for this account.
  depends_on = [
    kubernetes_namespace.platform_system
  ]
}
