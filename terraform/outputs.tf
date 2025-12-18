output "alb_url" {
  description = "URL publica de la aplicacion"
  value       = aws_lb.app_lb.dns_name
}