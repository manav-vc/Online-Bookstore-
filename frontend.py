import tkinter as tk
from tkinter import messagebox, ttk
import oracledb

# === SET YOUR ORACLE CONNECTION DETAILS ===
ORACLE_USERNAME = 'COMP214_M25_zor_81'
ORACLE_PASSWORD = 'password'
# or: ORACLE_DSN = 'oracle1.centennialcollege.ca:1521/SQLD'
ORACLE_DSN = '199.212.26.208:1521/SQLD'

def connect_db():
    try:
        conn = oracledb.connect(user=ORACLE_USERNAME, password=ORACLE_PASSWORD, dsn=ORACLE_DSN)
        return conn
    except oracledb.Error as err:
        messagebox.showerror("Connection Error", str(err))
        return None

def fetch_books():
    conn = connect_db()
    if not conn:
        return []
    cursor = conn.cursor()
    cursor.execute("SELECT book_id, title, author, price, stock_quantity FROM books WHERE is_active = 'Y'")
    books = cursor.fetchall()
    cursor.close()
    conn.close()
    return books

def place_order(customer_id, book_id, quantity, shipping_address, payment_method):
    conn = connect_db()
    if not conn:
        return
    try:
        cursor = conn.cursor()
        order_id = cursor.var(oracledb.NUMBER)
        cursor.callproc('bookstore_manager.place_order', [
            customer_id, book_id, quantity, shipping_address, payment_method, order_id
        ])
        conn.commit()
        messagebox.showinfo("Order Placed", f"Order placed successfully! Order ID: {int(order_id.getvalue())}")
    except oracledb.Error as err:
        messagebox.showerror("Order Error", str(err))
    except Exception as ex:
        messagebox.showerror("Error", str(ex))
    finally:
        conn.close()

def fetch_orders():
    """Fetch all orders with customer and book details"""
    conn = connect_db()
    if not conn:
        return []
    try:
        cursor = conn.cursor()
        query = """
        SELECT o.order_id, o.customer_id, 
               (c.first_name || ' ' || c.last_name) as customer_name,
               oi.book_id, b.title, oi.quantity, o.total_amount, 
               os.status_name as order_status, o.order_date, 
               o.shipping_address, o.payment_method
        FROM orders o
        JOIN customers c ON o.customer_id = c.customer_id
        JOIN order_items oi ON o.order_id = oi.order_id
        JOIN books b ON oi.book_id = b.book_id
        JOIN order_status os ON o.status_id = os.status_id
        ORDER BY o.order_date DESC
        """
        cursor.execute(query)
        orders = cursor.fetchall()
        cursor.close()
        conn.close()
        return orders
    except oracledb.Error as err:
        messagebox.showerror("Database Error", str(err))
        return []
    except Exception as ex:
        messagebox.showerror("Error", str(ex))
        return []

def update_order_status(order_id, new_status):
    """Update the status of an order with stock management"""
    conn = connect_db()
    if not conn:
        return False
    try:
        cursor = conn.cursor()
        
        # Get current order status and details
        cursor.execute("""
            SELECT o.status_id, os.status_name, oi.book_id, oi.quantity, b.title
            FROM orders o
            JOIN order_status os ON o.status_id = os.status_id
            JOIN order_items oi ON o.order_id = oi.order_id
            JOIN books b ON oi.book_id = b.book_id
            WHERE o.order_id = :order_id
        """, {'order_id': order_id})
        
        order_info = cursor.fetchone()
        if not order_info:
            messagebox.showerror("Error", "Order not found")
            return False
            
        current_status_id, current_status_name, book_id, quantity, book_title = order_info
        
        # Get the status_id for the new status
        cursor.execute("SELECT status_id FROM order_status WHERE status_name = :status", 
                      {'status': new_status})
        result = cursor.fetchone()
        
        if not result:
            messagebox.showerror("Invalid Status", f"Status '{new_status}' not found in system")
            return False
            
        new_status_id = result[0]
        
        # Check if we need to restore stock (cancelled or returned orders)
        stock_adjustment = 0
        adjustment_reason = ""
        
        if new_status in ['CANCELLED', 'RETURNED'] and current_status_name not in ['CANCELLED', 'RETURNED']:
            # Restore stock when cancelling or returning a non-cancelled order
            stock_adjustment = quantity
            adjustment_reason = f"Stock restored - Order {order_id} changed to {new_status}"
            
        elif current_status_name in ['CANCELLED', 'RETURNED'] and new_status not in ['CANCELLED', 'RETURNED']:
            # Check if we have enough stock to reactivate the order
            cursor.execute("SELECT stock_quantity FROM books WHERE book_id = :book_id", 
                          {'book_id': book_id})
            current_stock = cursor.fetchone()[0]
            
            if current_stock < quantity:
                messagebox.showerror("Insufficient Stock", 
                                   f"Cannot reactivate order. Available stock: {current_stock}, Required: {quantity}")
                return False
                
            # Reduce stock when reactivating from cancelled/returned
            stock_adjustment = -quantity
            adjustment_reason = f"Stock reduced - Order {order_id} reactivated from {current_status_name}"
        
        # Update the order status
        cursor.execute("UPDATE orders SET status_id = :status_id WHERE order_id = :order_id", 
                      {'status_id': new_status_id, 'order_id': order_id})
        
        # Update stock if needed
        if stock_adjustment != 0:
            # Get current stock
            cursor.execute("SELECT stock_quantity FROM books WHERE book_id = :book_id", 
                          {'book_id': book_id})
            old_stock = cursor.fetchone()[0]
            new_stock = old_stock + stock_adjustment
            
            # Update book stock
            cursor.execute("UPDATE books SET stock_quantity = :new_stock WHERE book_id = :book_id", 
                          {'new_stock': new_stock, 'book_id': book_id})
            
            # Log the inventory change
            cursor.execute("""
                INSERT INTO inventory_audit (audit_id, book_id, old_quantity, new_quantity, 
                                           quantity_change, change_reason, changed_by, change_date)
                VALUES (audit_seq.NEXTVAL, :book_id, :old_stock, :new_stock, 
                        :change, :reason, USER, SYSDATE)
            """, {
                'book_id': book_id,
                'old_stock': old_stock,
                'new_stock': new_stock,
                'change': stock_adjustment,
                'reason': adjustment_reason
            })
            
            # Show stock adjustment message
            if stock_adjustment > 0:
                messagebox.showinfo("Stock Restored", 
                                  f"Stock restored for '{book_title}': +{stock_adjustment} units")
            else:
                messagebox.showinfo("Stock Reduced", 
                                  f"Stock reduced for '{book_title}': {stock_adjustment} units")
        
        conn.commit()
        cursor.close()
        conn.close()
        return True
        
    except oracledb.Error as err:
        messagebox.showerror("Update Error", str(err))
        conn.rollback()
        return False
    except Exception as ex:
        messagebox.showerror("Error", str(ex))
        conn.rollback()
        return False

def fetch_inventory_audit():
    """Fetch inventory audit logs"""
    conn = connect_db()
    if not conn:
        return []
    try:
        cursor = conn.cursor()
        query = """
        SELECT ia.audit_id, ia.book_id, b.title, ia.old_quantity, 
               ia.new_quantity, ia.quantity_change, ia.change_reason, 
               ia.changed_by, ia.change_date
        FROM inventory_audit ia
        JOIN books b ON ia.book_id = b.book_id
        ORDER BY ia.change_date DESC
        """
        cursor.execute(query)
        audit_logs = cursor.fetchall()
        cursor.close()
        conn.close()
        return audit_logs
    except oracledb.Error as err:
        messagebox.showerror("Database Error", str(err))
        return []
    except Exception as ex:
        messagebox.showerror("Error", str(ex))
        return []

class BookstoreApp:
    def __init__(self, root):
        self.root = root
        root.title("📚 Online Bookstore Management System")
        root.geometry("1000x700")
        root.configure(bg='#f0f8ff')
        
        # Configure style for ttk widgets
        self.style = ttk.Style()
        self.style.theme_use('clam')
        
        # Configure custom styles
        self.style.configure('Title.TLabel', 
                           font=('Arial', 20, 'bold'),
                           background='#f0f8ff',
                           foreground='#2c3e50')
        
        self.style.configure('Heading.TLabel',
                           font=('Arial', 12, 'bold'),
                           background='#f0f8ff',
                           foreground='#34495e')
        
        self.style.configure('Custom.TButton',
                           font=('Arial', 10, 'bold'),
                           padding=10)
        
        # Main title
        title_label = ttk.Label(root, text="📚 Online Bookstore", style='Title.TLabel')
        title_label.pack(pady=20)
        
        # Create main container
        main_container = tk.Frame(root, bg='#f0f8ff')
        main_container.pack(fill=tk.BOTH, expand=True, padx=20, pady=10)
        
        # Books section
        books_section = tk.LabelFrame(main_container, 
                                    text="Available Books", 
                                    font=('Arial', 14, 'bold'),
                                    bg='#ffffff',
                                    fg='#2c3e50',
                                    relief='ridge',
                                    bd=2)
        books_section.pack(fill=tk.BOTH, expand=True, pady=(0, 10))
        
        # Books list frame with better styling
        self.list_frame = tk.Frame(books_section, bg='#ffffff')
        self.list_frame.pack(fill=tk.BOTH, expand=True, padx=10, pady=10)

        # Enhanced Listbox with better fonts and colors
        self.books_listbox = tk.Listbox(self.list_frame, 
                                      width=100, 
                                      height=20,
                                      font=('Consolas', 10),
                                      bg='#ffffff',
                                      fg='#2c3e50',
                                      selectbackground='#3498db',
                                      selectforeground='#ffffff',
                                      relief='sunken',
                                      bd=2)
        self.books_listbox.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)

        # Enhanced scrollbar
        self.scrollbar = tk.Scrollbar(self.list_frame, 
                                    orient="vertical",
                                    bg='#ecf0f1',
                                    troughcolor='#bdc3c7',
                                    activebackground='#3498db')
        self.scrollbar.config(command=self.books_listbox.yview)
        self.scrollbar.pack(side=tk.RIGHT, fill=tk.Y)
        self.books_listbox.config(yscrollcommand=self.scrollbar.set)
        
        # Buttons frame with better layout
        buttons_frame = tk.Frame(main_container, bg='#f0f8ff')
        buttons_frame.pack(fill=tk.X, pady=10)
        
        # Enhanced buttons with icons and better styling
        self.refresh_button = tk.Button(buttons_frame, 
                                      text="🔄 Refresh Book List",
                                      command=self.load_books,
                                      font=('Arial', 11, 'bold'),
                                      bg='#27ae60',
                                      fg='white',
                                      activebackground='#229954',
                                      activeforeground='white',
                                      relief='raised',
                                      bd=3,
                                      padx=20,
                                      pady=8,
                                      cursor='hand2')
        self.refresh_button.pack(side=tk.LEFT, padx=(0, 10))

        self.order_button = tk.Button(buttons_frame, 
                                    text="🛒 Place Order",
                                    command=self.open_order_window,
                                    font=('Arial', 11, 'bold'),
                                    bg='#3498db',
                                    fg='white',
                                    activebackground='#2980b9',
                                    activeforeground='white',
                                    relief='raised',
                                    bd=3,
                                    padx=20,
                                    pady=8,
                                    cursor='hand2')
        self.order_button.pack(side=tk.LEFT, padx=10)
        
        # Add Order Management button
        self.manage_orders_button = tk.Button(buttons_frame, 
                                            text="📋 Manage Orders",
                                            command=self.open_order_management,
                                            font=('Arial', 11, 'bold'),
                                            bg='#9b59b6',
                                            fg='white',
                                            activebackground='#8e44ad',
                                            activeforeground='white',
                                            relief='raised',
                                            bd=3,
                                            padx=20,
                                            pady=8,
                                            cursor='hand2')
        self.manage_orders_button.pack(side=tk.LEFT, padx=10)
        
        # Add Inventory Audit button
        self.inventory_audit_button = tk.Button(buttons_frame, 
                                              text="📊 Inventory Audit",
                                              command=self.open_inventory_audit,
                                              font=('Arial', 11, 'bold'),
                                              bg='#e67e22',
                                              fg='white',
                                              activebackground='#d35400',
                                              activeforeground='white',
                                              relief='raised',
                                              bd=3,
                                              padx=20,
                                              pady=8,
                                              cursor='hand2')
        self.inventory_audit_button.pack(side=tk.LEFT, padx=10)
        
        # Add status bar
        self.status_frame = tk.Frame(root, bg='#34495e', height=30)
        self.status_frame.pack(fill=tk.X, side=tk.BOTTOM)
        
        self.status_label = tk.Label(self.status_frame,
                                   text="Ready - Click 'Refresh Book List' to load books",
                                   bg='#34495e',
                                   fg='white',
                                   font=('Arial', 9),
                                   anchor='w')
        self.status_label.pack(fill=tk.X, padx=10, pady=5)

        # Load books initially
        self.load_books()

    def load_books(self):
        self.status_label.config(text="Loading books...")
        self.root.update()
        
        self.books_listbox.delete(0, tk.END)
        books = fetch_books()
        
        if not books:
            self.books_listbox.insert(tk.END, "No books available or connection failed.")
            self.status_label.config(text="No books loaded - Check connection")
            return
            
        for i, book in enumerate(books, 1):
            # Format book information nicely
            book_info = f"{i:2d}. ID: {book[0]:3d} | 📖 '{book[1][:40]:<40}' | ✍️  {book[2][:25]:<25} | 💰 ${book[3]:>6.2f} | 📦 Stock: {book[4]:>3d}"
            self.books_listbox.insert(tk.END, book_info)
        
        self.status_label.config(text=f"Loaded {len(books)} books successfully")
        
        # Add some visual feedback
        if books:
            self.books_listbox.selection_set(0)  # Select first item

    def open_order_window(self):
        selected = self.books_listbox.curselection()
        if not selected:
            messagebox.showwarning("No Book Selected", "Please select a book to order.")
            return

        book_index = selected[0]
        books = fetch_books()
        
        if not books or book_index >= len(books):
            messagebox.showerror("Error", "Selected book is no longer available.")
            return
            
        book_id = books[book_index][0]
        book_title = books[book_index][1]
        book_price = books[book_index][3]

        order_win = tk.Toplevel(self.root)
        order_win.title("🛒 Place Order")
        order_win.geometry("500x550")
        order_win.configure(bg='#f8f9fa')
        order_win.resizable(True, True)
        order_win.minsize(500, 550)
        
        # Center the window
        order_win.transient(self.root)
        order_win.grab_set()
        
        # Main frame
        main_frame = tk.Frame(order_win, bg='#ffffff', relief='ridge', bd=2)
        main_frame.pack(fill=tk.BOTH, expand=True, padx=20, pady=20)
        
        # Title
        title_frame = tk.Frame(main_frame, bg='#3498db', height=50)
        title_frame.pack(fill=tk.X, padx=0, pady=(0, 20))
        title_frame.pack_propagate(False)
        
        title_label = tk.Label(title_frame, 
                             text=f"📖 Ordering: {book_title[:30]}...",
                             font=('Arial', 14, 'bold'),
                             bg='#3498db',
                             fg='white')
        title_label.pack(expand=True)
        
        # Form frame
        form_frame = tk.Frame(main_frame, bg='#ffffff')
        form_frame.pack(fill=tk.BOTH, expand=True, padx=20)
        
        # Form fields with better styling
        fields = [
            ("👤 Customer ID:", "customer_id"),
            ("📦 Quantity:", "quantity"),
            ("📍 Shipping Address:", "shipping_address"),
            ("💳 Payment Method:", "payment_method")
        ]
        
        entries = {}
        
        for i, (label_text, field_name) in enumerate(fields):
            # Label
            label = tk.Label(form_frame, 
                           text=label_text,
                           font=('Arial', 11, 'bold'),
                           bg='#ffffff',
                           fg='#2c3e50',
                           anchor='w')
            label.grid(row=i, column=0, sticky='w', pady=(10, 5), padx=(0, 10))
            
            # Entry
            if field_name == "shipping_address":
                entry = tk.Text(form_frame, 
                              height=3, 
                              width=30,
                              font=('Arial', 10),
                              relief='sunken',
                              bd=2,
                              wrap=tk.WORD)
            else:
                entry = tk.Entry(form_frame, 
                               width=30,
                               font=('Arial', 10),
                               relief='sunken',
                               bd=2)
                
            entry.grid(row=i, column=1, sticky='ew', pady=(10, 5))
            entries[field_name] = entry
        
        # Set default values
        entries["quantity"].insert(0, "1")
        entries["payment_method"].insert(0, "CREDIT_CARD")
        
        # Configure grid weights
        form_frame.columnconfigure(1, weight=1)
        
        # Price info
        price_frame = tk.Frame(main_frame, bg='#e8f5e8', relief='ridge', bd=1)
        price_frame.pack(fill=tk.X, padx=20, pady=10)
        
        price_label = tk.Label(price_frame,
                             text=f"💰 Book Price: ${book_price:.2f} per unit",
                             font=('Arial', 11, 'bold'),
                             bg='#e8f5e8',
                             fg='#27ae60')
        price_label.pack(pady=10)
        
        # Buttons frame
        buttons_frame = tk.Frame(main_frame, bg='#ffffff')
        buttons_frame.pack(side=tk.BOTTOM, fill=tk.X, padx=20, pady=20)

        def submit_order():
            try:
                customer_id = int(entries["customer_id"].get())
                quantity = int(entries["quantity"].get())
                
                # Fix the shipping address extraction
                shipping_address = entries["shipping_address"].get("1.0", tk.END).strip()
                    
                payment_method = entries["payment_method"].get().strip()
                
                if not shipping_address:
                    messagebox.showerror("Error", "Shipping address is required!")
                    return
                    
                if quantity <= 0:
                    messagebox.showerror("Error", "Quantity must be greater than 0!")
                    return
                
                # Calculate total
                total = book_price * quantity
                
                # Confirm order
                confirm_msg = f"Order Summary:\n\nBook: {book_title}\nQuantity: {quantity}\nUnit Price: ${book_price:.2f}\nTotal: ${total:.2f}\n\nProceed with order?"
                
                if messagebox.askyesno("Confirm Order", confirm_msg):
                    place_order(customer_id, book_id, quantity, shipping_address, payment_method)
                    order_win.destroy()
                    self.load_books()  # Refresh the book list
                    
            except ValueError:
                messagebox.showerror("Input Error", "Please enter valid numeric values for Customer ID and Quantity.")
            except Exception as ex:
                messagebox.showerror("Error", str(ex))

        def cancel_order():
            order_win.destroy()

        # Styled buttons
        submit_btn = tk.Button(buttons_frame, 
                             text="✅ Submit Order",
                             command=submit_order,
                             font=('Arial', 11, 'bold'),
                             bg='#27ae60',
                             fg='white',
                             activebackground='#229954',
                             relief='raised',
                             bd=3,
                             padx=20,
                             pady=8,
                             cursor='hand2')
        submit_btn.pack(side=tk.RIGHT, padx=(10, 0))
        
        cancel_btn = tk.Button(buttons_frame,
                             text="❌ Cancel",
                             command=cancel_order,
                             font=('Arial', 11, 'bold'),
                             bg='#e74c3c',
                             fg='white',
                             activebackground='#c0392b',
                             relief='raised',
                             bd=3,
                             padx=20,
                             pady=8,
                             cursor='hand2')
        cancel_btn.pack(side=tk.RIGHT)
        
        # Focus on first entry
        entries["customer_id"].focus()

    def open_order_management(self):
        """Open the order management window"""
        order_win = tk.Toplevel(self.root)
        order_win.title("📋 Order Management System")
        order_win.geometry("1200x600")
        order_win.configure(bg='#f8f9fa')
        
        # Center the window
        order_win.transient(self.root)
        order_win.grab_set()
        
        # Main frame
        main_frame = tk.Frame(order_win, bg='#ffffff', relief='ridge', bd=2)
        main_frame.pack(fill=tk.BOTH, expand=True, padx=10, pady=10)
        
        # Title
        title_frame = tk.Frame(main_frame, bg='#9b59b6', height=50)
        title_frame.pack(fill=tk.X, padx=0, pady=(0, 10))
        title_frame.pack_propagate(False)
        
        title_label = tk.Label(title_frame, 
                             text="📋 Order Management & Status Updates",
                             font=('Arial', 16, 'bold'),
                             bg='#9b59b6',
                             fg='white')
        title_label.pack(expand=True)
        
        # Orders list frame
        list_frame = tk.Frame(main_frame, bg='#ffffff')
        list_frame.pack(fill=tk.BOTH, expand=True, padx=10, pady=10)
        
        # Create Treeview for better order display
        columns = ('Order ID', 'Customer', 'Book', 'Qty', 'Total', 'Status', 'Date', 'Payment')
        self.orders_tree = ttk.Treeview(list_frame, columns=columns, show='headings', height=15)
        
        # Configure columns
        self.orders_tree.heading('Order ID', text='Order ID')
        self.orders_tree.heading('Customer', text='Customer')
        self.orders_tree.heading('Book', text='Book Title')
        self.orders_tree.heading('Qty', text='Qty')
        self.orders_tree.heading('Total', text='Total ($)')
        self.orders_tree.heading('Status', text='Status')
        self.orders_tree.heading('Date', text='Order Date')
        self.orders_tree.heading('Payment', text='Payment')
        
        # Configure column widths
        self.orders_tree.column('Order ID', width=80)
        self.orders_tree.column('Customer', width=120)
        self.orders_tree.column('Book', width=200)
        self.orders_tree.column('Qty', width=50)
        self.orders_tree.column('Total', width=80)
        self.orders_tree.column('Status', width=100)
        self.orders_tree.column('Date', width=100)
        self.orders_tree.column('Payment', width=100)
        
        self.orders_tree.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
        
        # Scrollbar for treeview
        tree_scrollbar = tk.Scrollbar(list_frame, orient="vertical", command=self.orders_tree.yview)
        tree_scrollbar.pack(side=tk.RIGHT, fill=tk.Y)
        self.orders_tree.configure(yscrollcommand=tree_scrollbar.set)
        
        # Control buttons frame
        control_frame = tk.Frame(main_frame, bg='#ffffff')
        control_frame.pack(fill=tk.X, padx=10, pady=10)
        
        # Status update frame
        status_frame = tk.LabelFrame(control_frame, text="Update Order Status", 
                                   font=('Arial', 12, 'bold'),
                                   bg='#ffffff', fg='#2c3e50')
        status_frame.pack(fill=tk.X, pady=(0, 10))
        
        # Status selection
        tk.Label(status_frame, text="New Status:", 
                font=('Arial', 10, 'bold'), bg='#ffffff').pack(side=tk.LEFT, padx=10)
        
        self.status_var = tk.StringVar(value="PENDING")
        status_options = ["PENDING", "PROCESSING", "SHIPPED", "DELIVERED", "CANCELLED", "RETURNED"]
        status_combo = ttk.Combobox(status_frame, textvariable=self.status_var, 
                                  values=status_options, state="readonly", width=15)
        status_combo.pack(side=tk.LEFT, padx=10, pady=10)
        
        # Update button
        update_btn = tk.Button(status_frame, 
                             text="🔄 Update Status",
                             command=lambda: self.update_selected_order_status(order_win),
                             font=('Arial', 10, 'bold'),
                             bg='#f39c12',
                             fg='white',
                             activebackground='#e67e22',
                             relief='raised',
                             bd=2,
                             padx=15,
                             pady=5,
                             cursor='hand2')
        update_btn.pack(side=tk.LEFT, padx=10)
        
        # Action buttons frame
        buttons_frame = tk.Frame(control_frame, bg='#ffffff')
        buttons_frame.pack(fill=tk.X)
        
        # Refresh orders button
        refresh_btn = tk.Button(buttons_frame, 
                              text="🔄 Refresh Orders",
                              command=lambda: self.load_orders(order_win),
                              font=('Arial', 11, 'bold'),
                              bg='#27ae60',
                              fg='white',
                              activebackground='#229954',
                              relief='raised',
                              bd=3,
                              padx=20,
                              pady=8,
                              cursor='hand2')
        refresh_btn.pack(side=tk.LEFT, padx=(0, 10))
        
        # View details button
        details_btn = tk.Button(buttons_frame, 
                              text="👁️ View Details",
                              command=lambda: self.view_order_details(order_win),
                              font=('Arial', 11, 'bold'),
                              bg='#3498db',
                              fg='white',
                              activebackground='#2980b9',
                              relief='raised',
                              bd=3,
                              padx=20,
                              pady=8,
                              cursor='hand2')
        details_btn.pack(side=tk.LEFT, padx=10)
        
        # Close button
        close_btn = tk.Button(buttons_frame, 
                            text="❌ Close",
                            command=order_win.destroy,
                            font=('Arial', 11, 'bold'),
                            bg='#e74c3c',
                            fg='white',
                            activebackground='#c0392b',
                            relief='raised',
                            bd=3,
                            padx=20,
                            pady=8,
                            cursor='hand2')
        close_btn.pack(side=tk.RIGHT)
        
        # Load orders initially
        self.load_orders(order_win)
    
    def load_orders(self, parent_window):
        """Load orders into the treeview"""
        # Clear existing items
        for item in self.orders_tree.get_children():
            self.orders_tree.delete(item)
        
        orders = fetch_orders()
        
        if not orders:
            # Insert a message if no orders
            self.orders_tree.insert('', 'end', values=('No orders found', '', '', '', '', '', '', ''))
            return
        
        for order in orders:
            order_id, customer_id, customer_name, book_id, book_title, quantity, total_amount, order_status, order_date, shipping_address, payment_method = order
            
            # Format the date
            formatted_date = order_date.strftime("%Y-%m-%d") if order_date else "N/A"
            
            # Insert order into treeview
            self.orders_tree.insert('', 'end', values=(
                order_id,
                f"{customer_name} (ID: {customer_id})",
                book_title[:25] + "..." if len(book_title) > 25 else book_title,
                quantity,
                f"${total_amount:.2f}",
                order_status,
                formatted_date,
                payment_method
            ))
    
    def update_selected_order_status(self, parent_window):
        """Update the status of the selected order with enhanced confirmation"""
        selected_item = self.orders_tree.selection()
        
        if not selected_item:
            messagebox.showwarning("No Selection", "Please select an order to update.")
            return
        
        # Get the selected order details
        item_values = self.orders_tree.item(selected_item[0], 'values')
        
        if item_values[0] == 'No orders found':
            messagebox.showwarning("No Orders", "No orders available to update.")
            return
        
        order_id = item_values[0]
        current_status = item_values[5]
        new_status = self.status_var.get()
        book_title = item_values[2]
        quantity = item_values[3]
        
        if current_status == new_status:
            messagebox.showinfo("No Change", f"Order is already in '{new_status}' status.")
            return
        
        # Enhanced confirmation message with stock implications
        stock_message = ""
        if new_status in ['CANCELLED', 'RETURNED'] and current_status not in ['CANCELLED', 'RETURNED']:
            stock_message = f"\n⚠️ This will restore {quantity} units to stock for '{book_title}'"
        elif current_status in ['CANCELLED', 'RETURNED'] and new_status not in ['CANCELLED', 'RETURNED']:
            stock_message = f"\n⚠️ This will reduce stock by {quantity} units for '{book_title}'"
        
        confirm_msg = f"Update Order #{order_id} status from '{current_status}' to '{new_status}'?{stock_message}\n\nProceed with update?"
        
        if messagebox.askyesno("Confirm Status Update", confirm_msg):
            if update_order_status(order_id, new_status):
                messagebox.showinfo("Success", f"Order #{order_id} status updated to '{new_status}' successfully!")
                self.load_orders(parent_window)  # Refresh the orders list
                # Also refresh main book list to show updated stock
                if hasattr(self, 'load_books'):
                    self.load_books()
            else:
                messagebox.showerror("Error", "Failed to update order status.")
    
    def view_order_details(self, parent_window):
        """View detailed information about the selected order"""
        selected_item = self.orders_tree.selection()
        
        if not selected_item:
            messagebox.showwarning("No Selection", "Please select an order to view details.")
            return
        
        item_values = self.orders_tree.item(selected_item[0], 'values')
        
        if item_values[0] == 'No orders found':
            messagebox.showwarning("No Orders", "No orders available to view.")
            return
        
        # Get full order details
        orders = fetch_orders()
        order_id = item_values[0]
        
        # Find the full order details
        order_details = None
        for order in orders:
            if str(order[0]) == str(order_id):
                order_details = order
                break
        
        if not order_details:
            messagebox.showerror("Error", "Could not find order details.")
            return
        
        # Create details window
        details_win = tk.Toplevel(parent_window)
        details_win.title(f"📋 Order #{order_id} Details")
        details_win.geometry("500x400")
        details_win.configure(bg='#f8f9fa')
        details_win.resizable(False, False)
        
        # Main frame
        main_frame = tk.Frame(details_win, bg='#ffffff', relief='ridge', bd=2)
        main_frame.pack(fill=tk.BOTH, expand=True, padx=20, pady=20)
        
        # Title
        title_label = tk.Label(main_frame, 
                             text=f"Order #{order_id} Details",
                             font=('Arial', 16, 'bold'),
                             bg='#ffffff',
                             fg='#2c3e50')
        title_label.pack(pady=(10, 20))
        
        # Details frame
        details_frame = tk.Frame(main_frame, bg='#ffffff')
        details_frame.pack(fill=tk.BOTH, expand=True, padx=20)
        
        # Order details
        order_id, customer_id, customer_name, book_id, book_title, quantity, total_amount, order_status, order_date, shipping_address, payment_method = order_details
        
        details_text = f"""
📋 Order ID: {order_id}
👤 Customer: {customer_name} (ID: {customer_id})
📖 Book: {book_title} (ID: {book_id})
📦 Quantity: {quantity}
💰 Total Amount: ${total_amount:.2f}
📊 Status: {order_status}
📅 Order Date: {order_date.strftime("%Y-%m-%d %H:%M:%S") if order_date else "N/A"}
💳 Payment Method: {payment_method}

📍 Shipping Address:
{shipping_address}
        """
        
        details_label = tk.Label(details_frame,
                               text=details_text,
                               font=('Arial', 11),
                               bg='#ffffff',
                               fg='#2c3e50',
                               justify='left',
                               anchor='nw')
        details_label.pack(fill=tk.BOTH, expand=True)
        
        # Close button
        close_btn = tk.Button(main_frame,
                            text="✅ Close",
                            command=details_win.destroy,
                            font=('Arial', 11, 'bold'),
                            bg='#3498db',
                            fg='white',
                            activebackground='#2980b9',
                            relief='raised',
                            bd=3,
                            padx=20,
                            pady=8,
                            cursor='hand2')
        close_btn.pack(pady=20)

    def open_inventory_audit(self):
        """Open the inventory audit window"""
        audit_win = tk.Toplevel(self.root)
        audit_win.title("📊 Inventory Audit Trail")
        audit_win.geometry("1300x700")
        audit_win.configure(bg='#f8f9fa')
        
        # Center the window
        audit_win.transient(self.root)
        audit_win.grab_set()
        
        # Main frame
        main_frame = tk.Frame(audit_win, bg='#ffffff', relief='ridge', bd=2)
        main_frame.pack(fill=tk.BOTH, expand=True, padx=10, pady=10)
        
        # Title
        title_frame = tk.Frame(main_frame, bg='#e67e22', height=50)
        title_frame.pack(fill=tk.X, padx=0, pady=(0, 10))
        title_frame.pack_propagate(False)
        
        title_label = tk.Label(title_frame, 
                             text="📊 Inventory Audit Trail & Stock Movement History",
                             font=('Arial', 16, 'bold'),
                             bg='#e67e22',
                             fg='white')
        title_label.pack(expand=True)
        
        # Audit list frame
        list_frame = tk.Frame(main_frame, bg='#ffffff')
        list_frame.pack(fill=tk.BOTH, expand=True, padx=10, pady=10)
        
        # Create Treeview for audit display
        columns = ('Audit ID', 'Book ID', 'Book Title', 'Old Stock', 'New Stock', 'Change', 'Reason', 'Changed By', 'Date')
        self.audit_tree = ttk.Treeview(list_frame, columns=columns, show='headings', height=20)
        
        # Configure columns
        self.audit_tree.heading('Audit ID', text='Audit ID')
        self.audit_tree.heading('Book ID', text='Book ID')
        self.audit_tree.heading('Book Title', text='Book Title')
        self.audit_tree.heading('Old Stock', text='Old Stock')
        self.audit_tree.heading('New Stock', text='New Stock')
        self.audit_tree.heading('Change', text='Change')
        self.audit_tree.heading('Reason', text='Reason')
        self.audit_tree.heading('Changed By', text='Changed By')
        self.audit_tree.heading('Date', text='Date/Time')
        
        # Configure column widths
        self.audit_tree.column('Audit ID', width=80)
        self.audit_tree.column('Book ID', width=80)
        self.audit_tree.column('Book Title', width=200)
        self.audit_tree.column('Old Stock', width=80)
        self.audit_tree.column('New Stock', width=80)
        self.audit_tree.column('Change', width=80)
        self.audit_tree.column('Reason', width=300)
        self.audit_tree.column('Changed By', width=100)
        self.audit_tree.column('Date', width=150)
        
        self.audit_tree.pack(side=tk.LEFT, fill=tk.BOTH, expand=True)
        
        # Scrollbar for treeview
        audit_scrollbar = tk.Scrollbar(list_frame, orient="vertical", command=self.audit_tree.yview)
        audit_scrollbar.pack(side=tk.RIGHT, fill=tk.Y)
        self.audit_tree.configure(yscrollcommand=audit_scrollbar.set)
        
        # Control buttons frame
        control_frame = tk.Frame(main_frame, bg='#ffffff')
        control_frame.pack(fill=tk.X, padx=10, pady=10)
        
        # Info frame
        info_frame = tk.LabelFrame(control_frame, text="Audit Information", 
                                 font=('Arial', 12, 'bold'),
                                 bg='#ffffff', fg='#2c3e50')
        info_frame.pack(fill=tk.X, pady=(0, 10))
        
        info_text = tk.Label(info_frame,
                           text="📋 This shows all inventory movements including order placements, cancellations, returns, and manual adjustments.",
                           font=('Arial', 10),
                           bg='#ffffff',
                           fg='#7f8c8d',
                           wraplength=800)
        info_text.pack(pady=10, padx=10)
        
        # Action buttons frame
        buttons_frame = tk.Frame(control_frame, bg='#ffffff')
        buttons_frame.pack(fill=tk.X)
        
        # Refresh audit button
        refresh_audit_btn = tk.Button(buttons_frame, 
                                    text="🔄 Refresh Audit Log",
                                    command=lambda: self.load_audit_logs(audit_win),
                                    font=('Arial', 11, 'bold'),
                                    bg='#27ae60',
                                    fg='white',
                                    activebackground='#229954',
                                    relief='raised',
                                    bd=3,
                                    padx=20,
                                    pady=8,
                                    cursor='hand2')
        refresh_audit_btn.pack(side=tk.LEFT, padx=(0, 10))
        
        # Export button (placeholder for future enhancement)
        export_btn = tk.Button(buttons_frame, 
                             text="📄 Export Report",
                             command=lambda: messagebox.showinfo("Feature Coming Soon", "Export functionality will be available in future version"),
                             font=('Arial', 11, 'bold'),
                             bg='#3498db',
                             fg='white',
                             activebackground='#2980b9',
                             relief='raised',
                             bd=3,
                             padx=20,
                             pady=8,
                             cursor='hand2')
        export_btn.pack(side=tk.LEFT, padx=10)
        
        # Close button
        close_audit_btn = tk.Button(buttons_frame, 
                                  text="❌ Close",
                                  command=audit_win.destroy,
                                  font=('Arial', 11, 'bold'),
                                  bg='#e74c3c',
                                  fg='white',
                                  activebackground='#c0392b',
                                  relief='raised',
                                  bd=3,
                                  padx=20,
                                  pady=8,
                                  cursor='hand2')
        close_audit_btn.pack(side=tk.RIGHT)
        
        # Load audit logs initially
        self.load_audit_logs(audit_win)
    
    def load_audit_logs(self, parent_window):
        """Load inventory audit logs into the treeview"""
        # Clear existing items
        for item in self.audit_tree.get_children():
            self.audit_tree.delete(item)
        
        audit_logs = fetch_inventory_audit()
        
        if not audit_logs:
            # Insert a message if no audit logs
            self.audit_tree.insert('', 'end', values=('No audit logs found', '', '', '', '', '', '', '', ''))
            return
        
        for log in audit_logs:
            audit_id, book_id, book_title, old_qty, new_qty, change, reason, changed_by, change_date = log
            
            # Format the date
            formatted_date = change_date.strftime("%Y-%m-%d %H:%M:%S") if change_date else "N/A"
            
            # Color code the change
            change_display = f"{change:+d}" if change != 0 else "0"
            
            # Insert audit log into treeview
            item_id = self.audit_tree.insert('', 'end', values=(
                audit_id,
                book_id,
                book_title[:30] + "..." if len(book_title) > 30 else book_title,
                old_qty,
                new_qty,
                change_display,
                reason[:50] + "..." if len(reason) > 50 else reason,
                changed_by,
                formatted_date
            ))
            
            # Color code positive/negative changes
            if change > 0:
                self.audit_tree.set(item_id, 'Change', f"+{change}")
            elif change < 0:
                self.audit_tree.set(item_id, 'Change', f"{change}")

if __name__ == "__main__":
    root = tk.Tk()
    app = BookstoreApp(root)
    root.mainloop()