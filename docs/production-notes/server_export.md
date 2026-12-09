# Exporting Headless Linux Server from Godot and running it on AWS

## AWS setup
1. Launch an AWS EC2 instance (ensure there's enough compute) (just use AWS docs if u forgot, it's actually intuitive).
2. *very important* add a security group rule to allow **UDP** traffic from any IP address (0.0.0.0/0)

## Godot Headless Server Export
1. Use Linux Preset
2. Ensure in resources, the dropdown setting is "Export all resources in the project", NOT "Export as dedicated server" (this causes a segmentation fault when trying to run on the linux instance for some reason).
3. I think check remote enabled or somethign like that.

## Transferring the exported server files to the linux server
1. scp -i antsy-airlines-key.pem <server_export_name>.* ubuntu@<PUBLIC ipv4 address of the EC2 instance>:~/
- side note: you need to transfer both th .x86_64 and .pck. The wildcard in the command above handles that

## This doc is for servers, but a note on client:
1. After launching ur EC2 instance, ensure in @high_level_network_handler.gd that the DEFAULT_HOST variable is set to your public IPv4 address shown on the lanched EC2 instance's details page.

## Running the export on the deployed Linux server:
chmod +x <server_name>.x86_64
./<serve_name>.86_64 --server --headless
