###########################
# PROVIDER CONFIG
###########################
provider "aws" {
  region     = "ap-south-1"   # Mumbai
  access_key = ""
  secret_key = ""
}

###########################
# VPC
###########################
resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"
}

###########################
# SUBNETS
###########################

# Public Subnet 1 (Web)
resource "aws_subnet" "public1" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.1.0/24"
  availability_zone = "ap-south-1a"
  map_public_ip_on_launch = true
}

# Public Subnet 2 (App)
resource "aws_subnet" "public2" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.2.0/24"
  availability_zone = "ap-south-1b"
  map_public_ip_on_launch = true
}

# Private Subnet (DB)
resource "aws_subnet" "private_db" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "10.0.3.0/24"
  availability_zone = "ap-south-1a"
}

###########################
# INTERNET GATEWAY
###########################
resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
}

###########################
# ROUTE TABLE
###########################
resource "aws_route_table" "public_rt" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }
}

# Attach route table to public subnets
resource "aws_route_table_association" "pub1_assoc" {
  subnet_id      = aws_subnet.public1.id
  route_table_id = aws_route_table.public_rt.id
}

resource "aws_route_table_association" "pub2_assoc" {
  subnet_id      = aws_subnet.public2.id
  route_table_id = aws_route_table.public_rt.id
}

###########################
# SECURITY GROUPS
###########################

# ALB SG
resource "aws_security_group" "alb_sg" {
  vpc_id = aws_vpc.main.id

  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

# APP SG
resource "aws_security_group" "app_sg" {
  vpc_id = aws_vpc.main.id

  ingress {
    from_port       = 8080
    to_port         = 8080
    protocol        = "tcp"
    security_groups = [aws_security_group.alb_sg.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

###########################
# APPLICATION LOAD BALANCER
###########################
resource "aws_lb" "alb" {
  name               = "web-alb"
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb_sg.id]
  subnets            = [aws_subnet.public1.id, aws_subnet.public2.id]
}

resource "aws_lb_target_group" "tg" {
  name     = "app-tg"
  port     = 8080
  protocol = "HTTP"
  vpc_id   = aws_vpc.main.id
}

resource "aws_lb_listener" "listener" {
  load_balancer_arn = aws_lb.alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.tg.arn
  }
}

###########################
# EC2 INSTANCES
###########################

# APP SERVER (public)
resource "aws_instance" "app" {
  ami                    = "ami-0f5ee92e2d63afc18" # Ubuntu 22.04 AMI Mumbai
  instance_type          = "t3.micro"
  subnet_id              = aws_subnet.public1.id
  security_groups        = [aws_security_group.app_sg.id]
  associate_public_ip_address = true

  user_data = <<EOF
#!/bin/bash
apt update -y
apt install -y apache2
echo "App Server Running" > /var/www/html/index.html
systemctl start apache2
systemctl enable apache2
EOF

  tags = {
    Name = "app-server"
  }
}

# Attach APP to load balancer
resource "aws_lb_target_group_attachment" "attach_app" {
  target_group_arn = aws_lb_target_group.tg.arn
  target_id        = aws_instance.app.id
  port             = 8080
}

###########################
# OUTPUT
###########################
output "alb_dns" {
  value = aws_lb.alb.dns_name
}