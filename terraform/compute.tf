# 1. Buscador de Imagen (Amazon Linux 2023)
data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

# 2. Grupo de Seguridad (Firewall)
resource "aws_security_group" "web_sg" {
  name   = "docker-web-sg"
  vpc_id = aws_vpc.main.id

  # Puerto 80: Frontend
  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  # Puerto 5000: Backend
  ingress {
    from_port   = 5000
    to_port     = 5000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  # Salida a Internet (Para descargar Docker e Imágenes)
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# 3. Launch Template (Plano de la Instancia)
resource "aws_launch_template" "app_template" {
  name_prefix   = "docker-app-"
  image_id      = data.aws_ami.amazon_linux.id
  instance_type = "t2.micro"

  vpc_security_group_ids = [aws_security_group.web_sg.id]

  # SCRIPT DE INSTALACIÓN (USER DATA)
  user_data = base64encode(<<-EOF
              #!/bin/bash
              yum update -y
              yum install -y docker
              systemctl start docker
              systemctl enable docker
              usermod -a -G docker ec2-user

              # Reemplaza 'TU_USUARIO_DOCKER' por tu usuario real
              docker pull aledve/mi-proyecto-backend:latest
              docker pull aledve/mi-proyecto-frontend:latest

              # Correr contenedores
              docker run -d -p 5000:5000 aledve/mi-proyecto-backend:latest
              docker run -d -p 80:80 aledve/mi-proyecto-frontend:latest
              EOF
  )
}

# 4. Load Balancer (ALB)
resource "aws_lb" "app_lb" {
  name               = "practica2-lb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.web_sg.id]
  subnets            = [aws_subnet.public_1.id, aws_subnet.public_2.id]
}

# Target Group (Grupo de Destino)
resource "aws_lb_target_group" "app_tg" {
  name     = "practica2-tg"
  port     = 80
  protocol = "HTTP"
  vpc_id   = aws_vpc.main.id
  target_type = "instance"
  health_check {
    path = "/"
    protocol = "HTTP"
    matcher = "200"
    interval = 30
    timeout = 5
    healthy_threshold = 2
    unhealthy_threshold = 2
  }
}

# Listener (El oído del LB)
resource "aws_lb_listener" "front_end" {
  load_balancer_arn = aws_lb.app_lb.arn
  port              = "80"
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.app_tg.arn
  }
}

# 5. Auto Scaling Group (El Gerente)
resource "aws_autoscaling_group" "app_asg" {
  desired_capacity    = 3  # Te pidieron de 3 a 4
  max_size            = 4
  min_size            = 3
  vpc_zone_identifier = [aws_subnet.public_1.id, aws_subnet.public_2.id]
  target_group_arns   = [aws_lb_target_group.app_tg.arn]

  launch_template {
    id      = aws_launch_template.app_template.id
    version = "$Latest"
  }
}